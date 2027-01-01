#!/usr/bin/env node
/**
 * TagCarry Node.js 20/22+ Zero-Dependency ESM API & CLI Wrapper.
 * Connects strictly to a loopback TagCarry server (`http://127.0.0.1:8765`)
 * unless `allowRemote: true` or `TAGCARRY_ALLOW_REMOTE=1` is explicitly set.
 */

import { readFile, writeFile, mkdir } from 'node:fs/promises';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

// NODE_USE_ENV_PROXY sends every request through the company proxy, but this computer needs none
for (const name of ['NO_PROXY', 'no_proxy']) {
  process.env[name] = [process.env[name], '127.0.0.1', 'localhost', '::1'].filter(Boolean).join(',');
}

const TRANSIENT_STATUS = new Set([429, 502, 503, 504]);
const LOOPBACK_HOSTS = new Set(['127.0.0.1', 'localhost', '::1', '[::1]']);

function validateBaseUrl(rawUrl, allowRemote = false) {
  const url = new URL(rawUrl);
  if (url.protocol !== 'http:' && url.protocol !== 'https:') {
    throw new Error(`Invalid protocol for TagCarry API URL: ${url.protocol}`);
  }
  if (!allowRemote && !LOOPBACK_HOSTS.has(url.hostname.toLowerCase())) {
    throw new Error(`Refusing non-loopback TagCarry URL ${rawUrl} (pass allowRemote: true to override).`);
  }
  return `${url.origin}${url.pathname.replace(/\/+$/, '')}`;
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

export class TagCarryApiClient {
  constructor(options = {}) {
    const rawUrl = options.baseUrl || process.env.TAGCARRY_API_URL || 'http://127.0.0.1:8765';
    const allowRemote = Boolean(options.allowRemote || process.env.TAGCARRY_ALLOW_REMOTE === '1');
    this.baseUrl = validateBaseUrl(rawUrl, allowRemote);
    this.redirect = allowRemote ? 'follow' : 'error'; // else another program on this port could send the PDF anywhere
    this.maxRetries = Math.max(1, Number(options.maxRetries || 3));
    this.retryBackoffMs = Math.max(50, Number(options.retryBackoffMs || 350));
    this.timeoutMs = Math.max(1000, Number(options.timeoutMs || 120_000));
  }

  async _fetch(endpoint, init = {}) {
    const url = `${this.baseUrl}${endpoint}`;
    let lastError;
    for (let attempt = 0; attempt < this.maxRetries; attempt++) {
      const controller = new AbortController();
      const timer = setTimeout(() => controller.abort(), this.timeoutMs);
      try {
        const res = await fetch(url, { ...init, redirect: this.redirect, signal: controller.signal });
        clearTimeout(timer);
        if (!res.ok) {
          const text = await res.text();
          if (TRANSIENT_STATUS.has(res.status) && attempt + 1 < this.maxRetries) {
            await sleep(this.retryBackoffMs * 2 ** attempt);
            continue;
          }
          const err = new Error(`HTTP ${res.status} ${url}: ${text}`);
          err.statusCode = res.status;
          throw err;
        }
        return res;
      } catch (err) {
        clearTimeout(timer);
        lastError = err;
        const isHttpError = typeof err?.statusCode === 'number';
        // After a timeout the server may still be working: sending the file again would start a second job
        const neverArrived = err?.cause?.code === 'ECONNREFUSED';
        const isRetryable = isHttpError
          ? TRANSIENT_STATUS.has(err.statusCode)
          : neverArrived || (init.method || 'GET') === 'GET';
        if (attempt + 1 < this.maxRetries && isRetryable) {
          await sleep(this.retryBackoffMs * 2 ** attempt);
          continue;
        }
        throw err;
      }
    }
    throw lastError;
  }

  async health() {
    return (await this._fetch('/api/v1/health')).json();
  }

  async metrics() {
    return (await this._fetch('/api/v1/metrics')).json();
  }

  async doctor() {
    return (await this._fetch('/api/v1/doctor')).json();
  }

  async audit(pdfPath, { runVerapdf = true } = {}) {
    const form = new FormData();
    form.set('run_verapdf', String(Boolean(runVerapdf)));
    const buf = await readFile(pdfPath);
    form.set('file', new Blob([buf], { type: 'application/pdf' }), path.basename(pdfPath));
    return (await this._fetch('/api/v1/audit', { method: 'POST', body: form })).json();
  }

  async diff(v1Path, v2Path) {
    const form = new FormData();
    form.set('v1_file', new Blob([await readFile(v1Path)], { type: 'application/pdf' }), path.basename(v1Path));
    form.set('v2_file', new Blob([await readFile(v2Path)], { type: 'application/pdf' }), path.basename(v2Path));
    return (await this._fetch('/api/v1/diff', { method: 'POST', body: form })).json();
  }

  async repair(targetPath, { outPath = null, refV1Path = null, lang = 'en-US', mergeSplitSpans = false, runVerapdf = true, maxPages = 0 } = {}) {
    const form = new FormData();
    form.set('v2_file', new Blob([await readFile(targetPath)], { type: 'application/pdf' }), path.basename(targetPath));
    if (refV1Path) {
      form.set('v1_file', new Blob([await readFile(refV1Path)], { type: 'application/pdf' }), path.basename(refV1Path));
    }
    form.set('lang', lang);
    form.set('merge_split_spans', String(Boolean(mergeSplitSpans)));
    form.set('run_verapdf', String(Boolean(runVerapdf)));
    form.set('max_pages', String(Math.max(0, Number(maxPages))));

    const manifest = await (await this._fetch('/api/v1/analyze', { method: 'POST', body: form })).json();
    if (outPath) {
      const pdfUrl = manifest.download_pdf_url || `/api/v1/jobs/${manifest.job_id}/repaired.pdf`;
      const pdfRes = await this._fetch(pdfUrl);
      await mkdir(path.dirname(outPath), { recursive: true });
      await writeFile(outPath, Buffer.from(await pdfRes.arrayBuffer()));
    }
    return manifest;
  }

  // earlierPaths: PDFs or one ZIP file with the good tags. The server pairs the files by name.
  async submitAsyncBatch(filePaths, { lang = 'en-US', runVerapdf = false, idempotencyKey = null, earlierPaths = [] } = {}) {
    if (!Array.isArray(filePaths) || filePaths.length === 0) {
      throw new Error('Provide one or more PDF files or a single .zip archive.');
    }
    const form = new FormData();
    form.set('lang', lang);
    form.set('run_verapdf', String(Boolean(runVerapdf)));
    await this._appendFiles(form, filePaths, 'files', 'zip_file');
    await this._appendFiles(form, earlierPaths, 'earlier_files', 'earlier_zip');
    const headers = idempotencyKey ? { 'Idempotency-Key': idempotencyKey } : {};
    return (await this._fetch('/api/v1/batches/async', { method: 'POST', body: form, headers })).json();
  }

  async _appendFiles(form, filePaths, pdfField, zipField) {
    const zips = filePaths.filter((fp) => fp.toLowerCase().endsWith('.zip'));
    const pdfs = filePaths.filter((fp) => fp.toLowerCase().endsWith('.pdf'));
    if (zips.length + pdfs.length < filePaths.length) {
      throw new Error('Only .pdf and .zip files are possible.');
    }
    if (zips.length > 1 || (zips.length === 1 && pdfs.length > 0)) {
      throw new Error('Provide either a single .zip archive or .pdf files (not multiple ZIPs or mixed ZIP+PDF).');
    }
    for (const fp of filePaths) {
      const isZip = zips.includes(fp);
      const type = isZip ? 'application/zip' : 'application/pdf';
      form.append(isZip ? zipField : pdfField, new Blob([await readFile(fp)], { type }), path.basename(fp));
    }
  }

  async waitTask(taskId, timeoutMs = 180_000) {
    const deadline = Date.now() + timeoutMs;
    while (true) {
      // The server must answer before this connection times out
      const wait = Math.max(0.5, Math.min(20, this.timeoutMs / 2000, (deadline - Date.now()) / 1000));
      const task = await (await this._fetch(`/api/v1/tasks/${encodeURIComponent(taskId)}/wait?timeout=${wait}`)).json();
      if (task.status !== 'queued' && task.status !== 'running') {
        return task;
      }
      if (Date.now() >= deadline) {
        throw new Error(`Timed out waiting for task ${taskId}`);
      }
      await sleep(300);
    }
  }
}

async function runCli(argv) {
  const [cmd, ...rest] = argv;
  if (!cmd || cmd === '--help' || cmd === '-h') {
    console.log('Usage: tagcarry-wrapper.mjs <health|doctor|metrics|audit|diff|repair|batch-async> [args...]');
    return 0;
  }
  const client = new TagCarryApiClient();
  if (cmd === 'health') {
    console.log(JSON.stringify(await client.health(), null, 2));
  } else if (cmd === 'doctor') {
    console.log(JSON.stringify(await client.doctor(), null, 2));
  } else if (cmd === 'metrics') {
    console.log(JSON.stringify(await client.metrics(), null, 2));
  } else if (cmd === 'audit') {
    if (!rest[0]) throw new Error('Missing PDF path for audit.');
    console.log(JSON.stringify(await client.audit(rest[0]), null, 2));
  } else if (cmd === 'diff') {
    if (!rest[0] || !rest[1]) throw new Error('Usage: diff <v1.pdf> <v2.pdf>');
    console.log(JSON.stringify(await client.diff(rest[0], rest[1]), null, 2));
  } else if (cmd === 'repair') {
    const [target, outPath, refV1] = rest;
    if (!target || !outPath) throw new Error('Usage: repair <target.pdf> <out.pdf> [v1.pdf]');
    console.log(JSON.stringify(await client.repair(target, { outPath, refV1Path: refV1 || null }), null, 2));
  } else if (cmd === 'batch-async') {
    if (rest.length === 0) throw new Error('Usage: batch-async <file1.pdf|archive.zip> ...');
    const submitted = await client.submitAsyncBatch(rest);
    const done = await client.waitTask(submitted.task_id);
    console.log(JSON.stringify(done, null, 2));
    if (done.status !== 'completed') return 1;
  } else {
    console.error(`Unknown command: ${cmd}`);
    return 1;
  }
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  runCli(process.argv.slice(2))
    .then((code) => process.exit(code))
    .catch((err) => {
      console.error([err.message || err, err.cause?.message].filter(Boolean).join(': '));
      process.exit(1);
    });
}
