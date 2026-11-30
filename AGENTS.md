# AGENTS.md — how to work on Clean11

Rules the owner gave while this script was built. Any AI agent or contributor must follow them.
Background and history: `CONTEXT.md`. User-facing documentation: `README.md`.

## Working with the owner

- **Propose first, apply later.** Present a list of changes (with impact and risk) and wait for explicit confirmation
  before changing the system. Read-only inspection is always fine.
- **The owner applies.** Elevated `-Apply` runs are executed by the owner (`sudo powershell … -Apply`). Read-only checks
  with `sudo` are fine. Don't try to work around a permission denial.
- **Be honest about trade-offs** (e.g. Defender, WebView2 updates, Print to PDF), then respect the owner's decision.
- **Verify, don't assume.** Measure before and after (`-Measure`), check logs (`logs\apply-*.csv`) and report errors plainly.
- Communicate with the owner in **Spanish**. These `.md` files are in English by request.

## Script design rules

- **Single file**: `Clean11.ps1`. Configuration (`$Config`) at the top, engine below, separated by `#region`.
- **Data-driven**: to change what is touched, edit the blocks in `$Config`. Each item carries a `Why`. Only add engine code
  for a new item *type* (an `Invoke-<Type>Items` function called from the main loop).
- **Simulation by default**; changes only with `-Apply`.
- **Idempotent**: safe to run many times. Already-correct items → `Ya correcto`; anything missing on the machine
  (services, tasks, apps, OEM software from other models) → `Omitido`, never an error.
- **Reversible where possible**: restore point + `state.json` written after every change; `-Restore` reverts it.
  Anything not reversible (folder deletion, driver packages, uninstalls) must be flagged in the block description and README.
- **Protected list**: services in `$Config.Protected` are never disabled by any block.
- **Portable to other Windows 11 LTSC machines**: use environment variables, never hardcoded user paths; guard
  hardware-dependent items with `UnlessHardware` (`Touch`, `WWAN`) and language items with `UnlessLanguage`.
- **Readable and extensible**: moderate comments (explain *why*, not *what*), comment-based help at the top kept valid
  for `Get-Help`, version number and changelog in `.NOTES`. Bump the version when behavior changes.
- **Technical constraints**: Windows PowerShell 5.1 only (the script refuses PowerShell 7); save as **UTF-8 with BOM**
  (Spanish characters); no `&&`, `??` or ternaries; don't name a function `R` (alias of `Invoke-History`);
  use CIM perf classes instead of `Get-Counter` (counter names are localized).
- Script comments and console output are in Spanish (keep it consistent unless asked to translate).

## Decisions already taken (don't revisit unless asked)

- Keep: smart card/DNIe, mobile hotspot, Windows Hello (fingerprint + face), incoming Remote Desktop, **HPSysInfoCap**.
- Remove: Edge, Edge Update and WebView2; Windows AI; telemetry; SysMain; Windows Search; printing.
- **Do not** block driver updates through Windows Update (tried and rejected).
- Defender is disabled by the owner by hand in Safe Mode; the script only offers an optional `Defender` block.
- Folder cleanup and driver-package removal are allowed only as clearly marked, non-reversible blocks.

## Owner's general style for new scripts

For *new* install/config scripts the owner prefers a **linear, top-to-bottom** layout with blocks delimited by long
`####` lines (`####  N. TITLE` … `####  END N. TITLE`), helper functions only for reusable bits, and system cleanup once at
the end. Clean11 predates that preference and stays data-driven; don't restructure it unless asked.
