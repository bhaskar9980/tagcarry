# Third-Party Notices & License Attribution

TagCarry includes and depends exclusively on permissive and weak-copyleft open-source components. **Zero AGPLv3 components** (`PyMuPDF`/`fitz`, `MuPDF`, `Ghostscript`) are included or permitted.

## Python Runtime Components

- **`pikepdf`** (`MPL-2.0`): PDF structure and content stream manipulation library (`https://github.com/pikepdf/pikepdf`). Bundled `libqpdf` (`Apache-2.0`).
- **`pypdfium2`** (`BSD-3-Clause` / `Apache-2.0` + Chromium PDFium dependency notices): Raster rendering engine. Redistributed desktop/Docker builds must retain PDFium's `BUILD_LICENSES/` attribution notices included in the installed wheel.
- **`Pillow`** (`MIT-CMU` / HPND): Image channel diffing and 3-panel visual heatmap generation.
- **`fonttools`** (`MIT`): TrueType font metrics parser for synthetic PDF fixtures.
- **`fastapi`**, **`pydantic`**, **`pydantic_core`**, **`anyio`**, **`h11`**, **`annotated-doc`**, **`annotated-types`**, **`typing-inspection`** (`MIT`) & **`uvicorn`**, **`starlette`**, **`click`**, **`lxml`**, **`idna`** (`BSD-3-Clause`) & **`python-multipart`**, **`opentelemetry-api`** (`Apache-2.0`) & **`packaging`** (`Apache-2.0` or `BSD-2-Clause`) & **`typing_extensions`** (`PSF-2.0`).

## Frontend & Typography Assets

- **`react`**, **`react-dom`**, **`tailwindcss`**, **`vite`** (`MIT`)
- **`@phosphor-icons/react`** (`MIT`): Copyright (c) 2020 Phosphor Icons.
- **Geist**, **Geist Mono** (`SIL Open Font License 1.1` / `OFL-1.1`, same license text as for Inter): Copyright 2024 The Geist Project Authors (`https://github.com/vercel/geist-font.git`). Part of the web app and of the product page.
- **`Inter-Regular.ttf`**, **`Inter-Bold.ttf`** (`SIL Open Font License 1.1` / `OFL-1.1`, full license text in the file `tagcarry/assets/OFL.txt` of the program): Copyright 2016 The Inter Project Authors. Used in the sample PDFs; font files are never sold standalone.

## Optional Validation Sidecar (`veraPDF 1.30.4`)

`veraPDF` is dual-licensed by the veraPDF Consortium under the GNU General Public License v3+ (`GPLv3+`) **and** the Mozilla Public License v2.0 or later (`MPLv2+`).

**License Election:** All TagCarry distributions, container images (`TAGCARRY_VERAPDF_LICENSE=MPL-2.0-or-later`), and subprocess invocations (`tagcarry/audit.py`) **explicitly elect `MPLv2+`**. `veraPDF` is executed strictly unmodified as a separate external CLI process reading files and emitting stdout JSON.

When a local Temurin OpenJDK JRE is bundled or used to execute `veraPDF`, OpenJDK is licensed unmodified under **`GPLv2 with Classpath Exception`**.
