# Prepare your Windows app for Microsoft Store submission.

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-blue.svg)](https://docs.microsoft.com/powershell)

English | [한국어](README.ko.md)

`ms-store-submission-prep-skill` is an AI agent skill that prepares a WinUI 3, Windows App SDK, UWP, or MSIX-packaged Windows app for Microsoft Store submission. It updates `Package.appxmanifest` Store identity, creates `Package.StoreAssociation.xml`, generates a no-password PFX signing certificate with Basic Constraints and Code Signing EKU, and wires up local package signing settings — all from Partner Center values you already have.

## Highlights

- Updates `Package.appxmanifest` `Identity/@Name`, `Identity/@Publisher`, and `Properties/PublisherDisplayName` to match Partner Center.
- Creates or replaces `Package.StoreAssociation.xml` with supported locales inferred from `Strings/*/Resources.resw` or the manifest default language.
- Generates a no-password self-signed PFX with SHA256, DigitalSignature key usage, Basic Constraints (`CA=false`), and Code Signing EKU — exactly what MSIX packaging needs.
- Updates `<project>.csproj.user` with `AppxPackageSigningEnabled`, `PackageCertificateKeyFile`, and `PackageCertificateThumbprint`.
- Removes duplicate signing properties from the public `.csproj` so secrets stay out of version control.
- Validates the certificate (subject, thumbprint, private key, Basic Constraints, Code Signing EKU) without building.


## Requirements

- Windows 10 / 11 with PowerShell 5.1+ or PowerShell 7+
- `New-SelfSignedCertificate` cmdlet (built into Windows)
- A packaged Windows app project containing both `Package.appxmanifest` and a `.csproj`

## Usage

### 1. Get Partner Center values

Go to Partner Center, select your app from the app list, and open the **Overview** page. Expand the **View product identity** section. Drag from **Package/Identity/Name** down through **Store ID** and copy the entire block:

```
Package/Identity/Name
12345Publisher.MyApp
Package/Identity/Publisher
CN=00000000-0000-0000-0000-000000000000
Package/Properties/PublisherDisplayName
Publisher Name
Package Family Name (PFN)
12345Publisher.MyApp_abcdefghij123
Package SID
S-1-15-2-...
Store ID
9ABCDEF12345
```

### 2. Ask your AI agent

Paste the copied block along with the skill into your AI agent and ask it to prepare your project:

```
E:\Repos\MyApp 에 이 스킬을 적용해줘.

Package/Identity/Name
12345Publisher.MyApp
Package/Identity/Publisher
CN=00000000-0000-0000-0000-000000000000
Package/Properties/PublisherDisplayName
Publisher Name
Package Family Name (PFN)
12345Publisher.MyApp_abcdefghij123
Package SID
S-1-15-2-...
Store ID
9ABCDEF12345
```

The agent will run the automation script for you. You can also run it manually:

```powershell
& .\scripts\Prepare-MsStoreSubmission.ps1 `
    -ProjectFile "E:\Repos\MyApp\MyApp\MyApp.csproj" `
    -PackageIdentityName "12345Publisher.MyApp" `
    -Publisher "CN=00000000-0000-0000-0000-000000000000" `
    -PublisherDisplayName "Publisher Name" `
    -StoreId "9ABCDEF12345"
```

### Parameters

| Parameter | Required | Description |
|---|---|---|
| `-PackageIdentityName` | Yes | Partner Center `Package/Identity/Name` (e.g. `12345Publisher.MyApp`) |
| `-Publisher` | Yes | Partner Center `Package/Identity/Publisher` (e.g. `CN=...`) |
| `-PublisherDisplayName` | Yes | Partner Center `Package/Properties/PublisherDisplayName` |
| `-StoreId` | Yes | Partner Center Store ID (e.g. `9ABCDEF12345`) |
| `-ProjectDirectory` | No | Directory to search for a packaged project. Defaults to current location. |
| `-ProjectFile` | No | Explicit `.csproj` path. Overrides `-ProjectDirectory` search. |
| `-ReservedName` | No | Reserved product name. Defaults to the last segment of `PackageIdentityName`. |
| `-CertificateFileName` | No | PFX filename. Defaults to `<ProjectName>_StoreKey.pfx`. |
| `-DeveloperAccountType` | No | Defaults to `MSA`. |
| `-CertificateYears` | No | Certificate validity in years. Defaults to `5`. |

## What It Does

1. Locates the packaged project (`.csproj` next to `Package.appxmanifest`).
2. Updates `Package.appxmanifest` — `Identity/@Name`, `Identity/@Publisher`, `Properties/PublisherDisplayName`.
3. Infers supported locales from `Strings/*/Resources.resw` or the manifest default language.
4. Creates `Package.StoreAssociation.xml` with Publisher, PublisherDisplayName, locales, reserved name, and Store ID landing URL.
5. Generates a no-password PFX signing certificate with the exact publisher subject, Basic Constraints, and Code Signing EKU.
6. Validates the certificate (subject, thumbprint, private key, Basic Constraints, Code Signing EKU).
7. Removes `AppxPackageSigningEnabled`, `PackageCertificateKeyFile`, `PackageCertificateThumbprint` from the public `.csproj` if present.
8. Writes signing settings to `<project>.csproj.user` (local, typically gitignored).

## AI Agent Skill Installation

Copy or symlink the `SKILL.md` and `scripts/` directory into your AI agent's skills folder:

```
~/.codex/skills/ms-store-submission-prep/
├── SKILL.md
└── scripts/
    └── Prepare-MsStoreSubmission.ps1
```

For OpenCode, place it under `~/.config/opencode/skills/` or reference it in your `opencode.json`.

## .gitignore Recommendations

Keep these files out of version control:

```
*.pfx
*.csproj.user
Package.StoreAssociation.xml
```

## License

This skill is licensed under the [MIT License](LICENSE).

## Author

Created by [Howon Lee (airtaxi)](https://github.com/airtaxi).