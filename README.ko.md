# Windows 앱을 Microsoft Store 제출에 맞게 준비하세요.

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-blue.svg)](https://docs.microsoft.com/powershell)

[English](README.md) | 한국어

`ms-store-submission-prep-skill`은 WinUI 3, Windows App SDK, UWP, MSIX 패키지 Windows 앱을 Microsoft Store 제출에 맞게 준비하는 AI 에이전트 스킬입니다. Partner Center 값만 있으면 `Package.appxmanifest` 스토어 ID를 업데이트하고, `Package.StoreAssociation.xml`을 생성하고, Basic Constraints와 Code Signing EKU가 포함된 비밀번호 없는 PFX 서명 인증서를 만들고, 로컬 패키지 서명 설정을 연결합니다.

## 주요 기능

- `Package.appxmanifest`의 `Identity/@Name`, `Identity/@Publisher`, `Properties/PublisherDisplayName`을 Partner Center 값에 맞게 업데이트합니다.
- `Strings/*/Resources.resw` 또는 manifest 기본 언어에서 지원 로케일을 추론하여 `Package.StoreAssociation.xml`을 생성하거나 교체합니다.
- SHA256, DigitalSignature 키 사용, Basic Constraints(`CA=false`), Code Signing EKU가 포함된 비밀번호 없는 자체 서명 PFX를 생성합니다. MSIX 패키징에 필요한 정확한 구성입니다.
- `<project>.csproj.user`에 `AppxPackageSigningEnabled`, `PackageCertificateKeyFile`, `PackageCertificateThumbprint`를 설정합니다.
- 공개 `.csproj`에서 중복 서명 프로퍼티를 제거하여 비밀이 버전 관리에 노출되지 않도록 합니다.
- 빌드 없이 인증서를 검증합니다(Subject, Thumbprint, 개인키, Basic Constraints, Code Signing EKU).


## 요구 사항

- Windows 10 / 11 및 PowerShell 5.1+ 또는 PowerShell 7+
- `New-SelfSignedCertificate` cmdlet (Windows에 내장)
- `Package.appxmanifest`와 `.csproj`가 함께 있는 패키지 Windows 앱 프로젝트

## 사용 방법

### 1. Partner Center 값 가져오기

Partner Center에 접속하여 앱 목록에서 앱을 선택하고 **Overview** 페이지를 엽니다. **View product identity** 섹션을 펼친 후, **Package/Identity/Name**부터 **Store ID**까지 드래그하여 전체 블록을 복사합니다:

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

### 2. AI 에이전트에 요청하기

복사한 블록을 스킬과 함께 AI 에이전트에 붙여넣고 프로젝트 준비를 요청합니다:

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

에이전트가 자동으로 스크립트를 실행해 줍니다. 직접 실행할 수도 있습니다:

```powershell
& .\scripts\Prepare-MsStoreSubmission.ps1 `
    -ProjectFile "E:\Repos\MyApp\MyApp\MyApp.csproj" `
    -PackageIdentityName "12345Publisher.MyApp" `
    -Publisher "CN=00000000-0000-0000-0000-000000000000" `
    -PublisherDisplayName "Publisher Name" `
    -StoreId "9ABCDEF12345"
```

### 매개변수

| 매개변수 | 필수 | 설명 |
|---|---|---|
| `-PackageIdentityName` | 예 | Partner Center `Package/Identity/Name` (예: `12345Publisher.MyApp`) |
| `-Publisher` | 예 | Partner Center `Package/Identity/Publisher` (예: `CN=...`) |
| `-PublisherDisplayName` | 예 | Partner Center `Package/Properties/PublisherDisplayName` |
| `-StoreId` | 예 | Partner Center Store ID (예: `9ABCDEF12345`) |
| `-ProjectDirectory` | 아니오 | 패키지 프로젝트를 검색할 디렉토리. 기본값은 현재 위치. |
| `-ProjectFile` | 아니오 | 명시적 `.csproj` 경로. `-ProjectDirectory` 검색을 덮어씁니다. |
| `-ReservedName` | 아니오 | 예약된 제품 이름. 기본값은 `PackageIdentityName`의 마지막 세그먼트. |
| `-CertificateFileName` | 아니오 | PFX 파일명. 기본값은 `<ProjectName>_StoreKey.pfx`. |
| `-DeveloperAccountType` | 아니오 | 기본값 `MSA`. |
| `-CertificateYears` | 아니오 | 인증서 유효 기간(년). 기본값 `5`. |

## 수행 작업

1. 패키지 프로젝트를 찾습니다 (`Package.appxmanifest` 옆의 `.csproj`).
2. `Package.appxmanifest` 업데이트 — `Identity/@Name`, `Identity/@Publisher`, `Properties/PublisherDisplayName`.
3. `Strings/*/Resources.resw` 또는 manifest 기본 언어에서 지원 로케일을 추론합니다.
4. Publisher, PublisherDisplayName, 로케일, 예약 이름, Store ID 랜딩 URL로 `Package.StoreAssociation.xml`을 생성합니다.
5. 정확한 publisher subject, Basic Constraints, Code Signing EKU로 비밀번호 없는 PFX 서명 인증서를 생성합니다.
6. 인증서를 검증합니다 (subject, thumbprint, 개인키, Basic Constraints, Code Signing EKU).
7. 공개 `.csproj`에 `AppxPackageSigningEnabled`, `PackageCertificateKeyFile`, `PackageCertificateThumbprint`가 있으면 제거합니다.
8. 서명 설정을 `<project>.csproj.user`에 기록합니다 (로컬, 일반적으로 gitignore 대상).

## AI 에이전트 스킬 설치

`SKILL.md`와 `scripts/` 디렉토리를 AI 에이전트의 스킬 폴더에 복사하거나 심볼릭 링크합니다:

```
~/.codex/skills/ms-store-submission-prep/
├── SKILL.md
└── scripts/
    └── Prepare-MsStoreSubmission.ps1
```

OpenCode의 경우 `~/.config/opencode/skills/` 아래에 배치하거나 `opencode.json`에서 참조하세요.

## .gitignore 권장

다음 파일은 버전 관리에서 제외하세요:

```
*.pfx
*.csproj.user
Package.StoreAssociation.xml
```

## 라이선스

이 스킬은 [MIT License](LICENSE)로 배포됩니다.

## 작성자

[Howon Lee (airtaxi)](https://github.com/airtaxi)가 만들었습니다.