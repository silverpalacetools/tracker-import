# Silver Palace Tools - tracker import scripts

PowerShell scripts that read your Silver Palace gacha history (Revelation Records) and copy an import string for the
[Silver Palace Tools Gacha Tracker](https://silverpalacetools.com/tracker).

Paste the command for your language into Windows PowerShell, then paste the result on the tracker page.

**en**

```powershell
iwr -UseBasicParsing -Headers @{"User-Agent"="Mozilla/5.0"} https://raw.githubusercontent.com/silverpalacetools/tracker-import/main/en/import-tracker.ps1 | iex
```

**vi**

```powershell
iwr -UseBasicParsing -Headers @{"User-Agent"="Mozilla/5.0"} https://raw.githubusercontent.com/silverpalacetools/tracker-import/main/vi/import-tracker.ps1 | iex
```

**ko**

```powershell
iwr -UseBasicParsing -Headers @{"User-Agent"="Mozilla/5.0"} https://raw.githubusercontent.com/silverpalacetools/tracker-import/main/ko/import-tracker.ps1 | iex
```

**ja**

```powershell
iwr -UseBasicParsing -Headers @{"User-Agent"="Mozilla/5.0"} https://raw.githubusercontent.com/silverpalacetools/tracker-import/main/ja/import-tracker.ps1 | iex
```

**th**

```powershell
iwr -UseBasicParsing -Headers @{"User-Agent"="Mozilla/5.0"} https://raw.githubusercontent.com/silverpalacetools/tracker-import/main/th/import-tracker.ps1 | iex
```

- `import-tracker.ps1`: the standard method.
- `import-tracker.cert.ps1`: the certificate method, for when the standard one fails.

These files are generated and published automatically; changes made here are overwritten.
Licence: AGPL-3.0-only, see the header of each script.
