# TagCarry

**Keep the accessibility tags of your PDFs when you export a new version.**

You made a PDF accessible, with descriptions for pictures, headings and table headers. Then the text changes, and somebody exports the PDF again from InDesign, Word or Canva. Now most of that work is gone. TagCarry compares the new PDF with the earlier version. It puts the lost descriptions, headings and table headers back and shows you what a person still has to decide.

![Result of a check: no problems are left and the pages look the same as before](site/screenshot.png)

- **Your PDFs stay on your computer.** No upload and no account. It also works without internet.
- **You see what happened.** TagCarry lists every problem and repair, and compares the look of every page.
- **One PDF or many.** Use the web app, the command line or the API, or let your build server check every PDF.

**What it cannot do:** know the tags of new text (it asks you when new text looks like a heading, or when a new table has no header cells), add tags to a PDF that was exported without tags, write a description for a new or changed picture, or promise that a PDF meets the law (ADA Title II, Section 508, European Accessibility Act). A person has to check the result.

## Price

| Plan | Price | What you get |
|---|---|---|
| **Free** | $0 | Check and compare as many PDFs as you want, and see the whole result |
| **Team** | $199 per year | Save the repaired PDFs, one by one or many at once, on 5 computers. Build servers count too. With help by email |
| **Repair service** | $99 per PDF | You send the old and the new PDF and get the repaired PDF and a report back. Up to 50 pages, a PDF with 100 pages counts as two |

Try everything for 14 days, without payment and without your email address. After a payment, you can get a full refund within 14 days.

**How to buy:** open TagCarry, click **Plans**, then **Order**. TagCarry writes the order as an email: send it with your email program, or copy the text. You get the invoice by email, and the license key after your payment. You need no account. You can also just write to [bhaskar9980@gmail.com](mailto:bhaskar9980@gmail.com). For the repair service, you do not have to install anything.

## Install

### Windows

1. Download the newest `TagCarry-…-windows.zip` from [Releases](https://github.com/bhaskar9980/tagcarry/releases) and unpack it.
2. Double-click `tagcarry.exe`. Windows warns you the first time, because the program has no paid certificate. Click **More info**, then **Run anyway**.

Your browser opens with TagCarry.

### Mac, Linux and build servers

You need Python 3.11 or newer.

```bash
python3 -m venv ~/tagcarry
~/tagcarry/bin/pip install https://github.com/bhaskar9980/tagcarry/releases/download/v1.2.2/tagcarry-1.2.2-py3-none-any.whl
~/tagcarry/bin/tagcarry serve --open
```

The [user guide](docs/USER_GUIDE.md) shows how to use, update and remove TagCarry, and how to check PDFs on a [build server](docs/USER_GUIDE.md#5-build-servers-and-docker).

## How can I be sure that nothing is sent?

- **Switch off the network.** TagCarry works the same.
- **Read the code.** The package for Python is readable source code, and your IT department may look at every line.
- **Compare the checksum.** GitHub shows the SHA-256 checksum next to each file in Releases.
- **Do not install anything.** Order the repair service, or send us a PDF that is already public and see what TagCarry makes of it.

## Help and terms

Write to [bhaskar9980@gmail.com](mailto:bhaskar9980@gmail.com). The complete terms are in the [license agreement](LICENSE). TagCarry contains parts of other projects, see the [third-party notices](THIRD_PARTY_NOTICES.md).

- **Refund:** ask within 14 days after your payment, and you get everything back.
- **Privacy:** TagCarry sends nothing. If you write to us or order something, we keep your email and your order, because the tax office wants to see them. PDFs for the repair service are deleted 7 days after you got the result.

