param(
    [string]$ProjectDirectory = (Get-Location).Path,
    [string]$ProjectFile,
    [Parameter(Mandatory = $true)]
    [string]$PackageIdentityName,
    [Parameter(Mandatory = $true)]
    [string]$Publisher,
    [Parameter(Mandatory = $true)]
    [string]$PublisherDisplayName,
    [Parameter(Mandatory = $true)]
    [string]$StoreId,
    [string]$ReservedName,
    [string]$CertificateFileName,
    [string]$DeveloperAccountType = "MSA",
    [int]$CertificateYears = 5
)

$ErrorActionPreference = "Stop"

function Get-PackagedProjectFile {
    param(
        [string]$SearchDirectory,
        [string]$ExplicitProjectFile
    )

    if (-not [string]::IsNullOrWhiteSpace($ExplicitProjectFile)) {
        $resolvedProjectFile = Resolve-Path -LiteralPath $ExplicitProjectFile
        return Get-Item -LiteralPath $resolvedProjectFile.Path
    }

    $candidateProjectFiles = Get-ChildItem -LiteralPath $SearchDirectory -Recurse -File -Filter "*.csproj" |
        Where-Object {
            $_.FullName -notmatch "\\bin\\" -and
            $_.FullName -notmatch "\\obj\\" -and
            (Test-Path -LiteralPath (Join-Path $_.DirectoryName "Package.appxmanifest"))
        }

    if ($candidateProjectFiles.Count -eq 0) { throw "No packaged project was found under '$SearchDirectory'. Pass -ProjectFile." }
    if ($candidateProjectFiles.Count -gt 1) {
        $candidateList = ($candidateProjectFiles | ForEach-Object { $_.FullName }) -join [Environment]::NewLine
        throw "Multiple packaged projects were found. Pass -ProjectFile. Candidates:$([Environment]::NewLine)$candidateList"
    }

    return $candidateProjectFiles[0]
}

function Save-XmlDocument {
    param(
        [System.Xml.XmlDocument]$XmlDocument,
        [string]$Path,
        [switch]$PreserveFormatting
    )

    $xmlWriterSettings = [System.Xml.XmlWriterSettings]::new()
    $xmlWriterSettings.Encoding = [System.Text.UTF8Encoding]::new($false)
    $xmlWriterSettings.NewLineChars = "`r`n"
    $xmlWriterSettings.NewLineHandling = [System.Xml.NewLineHandling]::Replace

    if ($PreserveFormatting) {
        $xmlWriterSettings.Indent = $false
    }
    else {
        $xmlWriterSettings.Indent = $true
        $xmlWriterSettings.IndentChars = "  "
    }

    $xmlWriter = [System.Xml.XmlWriter]::Create($Path, $xmlWriterSettings)
    try { $XmlDocument.Save($xmlWriter) }
    finally { $xmlWriter.Dispose() }
}

function Get-ManifestNamespaceManager {
    param([System.Xml.XmlDocument]$ManifestDocument)

    $namespaceManager = [System.Xml.XmlNamespaceManager]::new($ManifestDocument.NameTable)
    $namespaceManager.AddNamespace("manifest", "http://schemas.microsoft.com/appx/manifest/foundation/windows10")
    Write-Output -NoEnumerate $namespaceManager
}

function Get-SupportedLocaleCodes {
    param(
        [string]$ApplicationProjectDirectory,
        [System.Xml.XmlDocument]$ManifestDocument,
        [System.Xml.XmlNamespaceManager]$ManifestNamespaceManager
    )

    $resourceDirectory = Join-Path $ApplicationProjectDirectory "Strings"
    $localeCodes = @()

    if (Test-Path -LiteralPath $resourceDirectory) {
        $localeCodes = Get-ChildItem -LiteralPath $resourceDirectory -Directory |
            Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName "Resources.resw") } |
            ForEach-Object { $_.Name.ToLowerInvariant() } |
            Sort-Object -Unique
    }

    if ($localeCodes.Count -eq 0) {
        $defaultLanguageElement = $ManifestDocument.SelectSingleNode("/manifest:Package/manifest:Resources/manifest:Resource", $ManifestNamespaceManager)
        if ($defaultLanguageElement -ne $null -and -not [string]::IsNullOrWhiteSpace($defaultLanguageElement.Language) -and $defaultLanguageElement.Language -ne "x-generate") {
            $localeCodes = @($defaultLanguageElement.Language.ToLowerInvariant())
        }
    }

    if ($localeCodes.Count -eq 0) { $localeCodes = @("en-us") }
    return $localeCodes
}

function Set-ChildElementText {
    param(
        [System.Xml.XmlDocument]$XmlDocument,
        [System.Xml.XmlElement]$ParentElement,
        [string]$ElementName,
        [string]$ElementNamespace,
        [string]$ElementText
    )

    $childElement = $ParentElement[$ElementName, $ElementNamespace]
    if ($childElement -eq $null) {
        $childElement = $XmlDocument.CreateElement($ElementName, $ElementNamespace)
        [void]$ParentElement.AppendChild($childElement)
    }

    $childElement.InnerText = $ElementText
    return $childElement
}

function New-StoreAssociationDocument {
    param(
        [string]$PackageIdentityNameValue,
        [string]$PublisherValue,
        [string]$PublisherDisplayNameValue,
        [string]$StoreIdValue,
        [string]$ReservedNameValue,
        [string]$DeveloperAccountTypeValue,
        [string[]]$LocaleCodes
    )

    $storeAssociationNamespace = "http://schemas.microsoft.com/appx/2010/storeassociation"
    $storeAssociationDocument = [System.Xml.XmlDocument]::new()
    $xmlDeclaration = $storeAssociationDocument.CreateXmlDeclaration("1.0", "utf-8", $null)
    [void]$storeAssociationDocument.AppendChild($xmlDeclaration)

    $storeAssociationElement = $storeAssociationDocument.CreateElement("StoreAssociation", $storeAssociationNamespace)
    [void]$storeAssociationDocument.AppendChild($storeAssociationElement)

    [void](Set-ChildElementText $storeAssociationDocument $storeAssociationElement "Publisher" $storeAssociationNamespace $PublisherValue)
    [void](Set-ChildElementText $storeAssociationDocument $storeAssociationElement "PublisherDisplayName" $storeAssociationNamespace $PublisherDisplayNameValue)
    [void](Set-ChildElementText $storeAssociationDocument $storeAssociationElement "DeveloperAccountType" $storeAssociationNamespace $DeveloperAccountTypeValue)
    [void](Set-ChildElementText $storeAssociationDocument $storeAssociationElement "GeneratePackageHash" $storeAssociationNamespace "http://www.w3.org/2001/04/xmlenc#sha256")

    $supportedLocalesElement = $storeAssociationDocument.CreateElement("SupportedLocales", $storeAssociationNamespace)
    [void]$storeAssociationElement.AppendChild($supportedLocalesElement)
    foreach ($localeCode in $LocaleCodes) {
        $languageElement = $storeAssociationDocument.CreateElement("Language", $storeAssociationNamespace)
        $languageElement.SetAttribute("Code", $localeCode)
        $languageElement.SetAttribute("InMinimumRequirementSet", "true")
        [void]$supportedLocalesElement.AppendChild($languageElement)
    }

    $productReservedInformationElement = $storeAssociationDocument.CreateElement("ProductReservedInfo", $storeAssociationNamespace)
    [void]$storeAssociationElement.AppendChild($productReservedInformationElement)
    [void](Set-ChildElementText $storeAssociationDocument $productReservedInformationElement "MainPackageIdentityName" $storeAssociationNamespace $PackageIdentityNameValue)

    $reservedNamesElement = $storeAssociationDocument.CreateElement("ReservedNames", $storeAssociationNamespace)
    [void]$productReservedInformationElement.AppendChild($reservedNamesElement)
    [void](Set-ChildElementText $storeAssociationDocument $reservedNamesElement "ReservedName" $storeAssociationNamespace $ReservedNameValue)

    $accountPackageIdentityNamesElement = $storeAssociationDocument.CreateElement("AccountPackageIdentityNames", $storeAssociationNamespace)
    [void]$storeAssociationElement.AppendChild($accountPackageIdentityNamesElement)

    $packageInformationListElement = $storeAssociationDocument.CreateElement("PackageInfoList", $storeAssociationNamespace)
    $packageInformationListElement.SetAttribute("LandingUrl", "https://developer.microsoft.com/dashboard/Application?appId=$StoreIdValue")
    [void]$storeAssociationElement.AppendChild($packageInformationListElement)

    return $storeAssociationDocument
}

function Set-ProjectUserProperty {
    param(
        [System.Xml.XmlDocument]$ProjectUserDocument,
        [System.Xml.XmlElement]$PropertyGroupElement,
        [string]$PropertyName,
        [string]$PropertyValue,
        [string]$ProjectNamespace
    )

    $propertyElement = $PropertyGroupElement[$PropertyName, $ProjectNamespace]
    if ($propertyElement -eq $null) {
        $propertyElement = $ProjectUserDocument.CreateElement($PropertyName, $ProjectNamespace)
        [void]$PropertyGroupElement.AppendChild($propertyElement)
    }

    $propertyElement.InnerText = $PropertyValue
}

function Remove-SigningPropertiesFromProjectFile {
    param([string]$ProjectFilePath)

    $projectNamespace = "http://schemas.microsoft.com/developer/msbuild/2003"
    $signingPropertyNames = @("AppxPackageSigningEnabled", "PackageCertificateKeyFile", "PackageCertificateThumbprint")
    $modified = $false

    $projectDocument = [System.Xml.XmlDocument]::new()
    $projectDocument.PreserveWhitespace = $true
    $projectDocument.Load($ProjectFilePath)

    $propertyGroupElements = $projectDocument.SelectNodes("//*[local-name()='PropertyGroup']")
    foreach ($propertyGroupElement in $propertyGroupElements) {
        foreach ($propertyName in $signingPropertyNames) {
            $propertyElement = $propertyGroupElement[$propertyName, $projectNamespace]
            if ($propertyElement -eq $null) {
                $propertyElement = $propertyGroupElement.SelectSingleNode("*[local-name()='$propertyName']")
            }
            if ($propertyElement -ne $null) {
                [void]$propertyGroupElement.RemoveChild($propertyElement)
                $modified = $true
            }
        }
    }

    if ($modified) { Save-XmlDocument $projectDocument $ProjectFilePath -PreserveFormatting }
    return $modified
}

function Update-ProjectUserFile {
    param(
        [string]$ProjectUserFilePath,
        [string]$CertificateFileNameValue,
        [string]$CertificateThumbprint
    )

    $projectNamespace = "http://schemas.microsoft.com/developer/msbuild/2003"
    $projectUserDocument = [System.Xml.XmlDocument]::new()

    if (Test-Path -LiteralPath $ProjectUserFilePath) {
        $projectUserDocument.Load($ProjectUserFilePath)
    }
    else {
        $xmlDeclaration = $projectUserDocument.CreateXmlDeclaration("1.0", "utf-8", $null)
        [void]$projectUserDocument.AppendChild($xmlDeclaration)
        $projectElement = $projectUserDocument.CreateElement("Project", $projectNamespace)
        $projectElement.SetAttribute("ToolsVersion", "Current")
        [void]$projectUserDocument.AppendChild($projectElement)
    }

    $propertyGroupElement = $projectUserDocument.DocumentElement["PropertyGroup", $projectNamespace]
    if ($propertyGroupElement -eq $null) {
        $propertyGroupElement = $projectUserDocument.CreateElement("PropertyGroup", $projectNamespace)
        [void]$projectUserDocument.DocumentElement.PrependChild($propertyGroupElement)
    }

    Set-ProjectUserProperty $projectUserDocument $propertyGroupElement "AppxPackageSigningEnabled" "True" $projectNamespace
    Set-ProjectUserProperty $projectUserDocument $propertyGroupElement "PackageCertificateKeyFile" $CertificateFileNameValue $projectNamespace
    Set-ProjectUserProperty $projectUserDocument $propertyGroupElement "PackageCertificateThumbprint" $CertificateThumbprint $projectNamespace

    Save-XmlDocument $projectUserDocument $ProjectUserFilePath
}

function New-NoPasswordCodeSigningCertificate {
    param(
        [string]$CertificatePath,
        [string]$CertificateSubject,
        [int]$CertificateValidityYears
    )

    if (Test-Path -LiteralPath $CertificatePath) { Remove-Item -LiteralPath $CertificatePath -Force }

    $certificate = New-SelfSignedCertificate `
        -Type Custom `
        -Subject $CertificateSubject `
        -CertStoreLocation "Cert:\CurrentUser\My" `
        -KeyExportPolicy Exportable `
        -KeyAlgorithm RSA `
        -KeyLength 2048 `
        -HashAlgorithm SHA256 `
        -KeyUsage DigitalSignature `
        -TextExtension @("2.5.29.19={text}CA=false", "2.5.29.37={text}1.3.6.1.5.5.7.3.3") `
        -NotAfter (Get-Date).AddYears($CertificateValidityYears)

    try {
        $emptyPassword = New-Object System.Security.SecureString
        [void](Export-PfxCertificate -Cert $certificate -FilePath $CertificatePath -Password $emptyPassword -Force)
        return $certificate.Thumbprint
    }
    finally {
        $certificateStorePath = "Cert:\CurrentUser\My\$($certificate.Thumbprint)"
        if (Test-Path -LiteralPath $certificateStorePath) { Remove-Item -LiteralPath $certificateStorePath -Force }
    }
}

function Test-NoPasswordCodeSigningCertificate {
    param(
        [string]$CertificatePath,
        [string]$ExpectedSubject,
        [string]$ExpectedThumbprint
    )

    $certificate = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new($CertificatePath, [System.String]::Empty, [System.Security.Cryptography.X509Certificates.X509KeyStorageFlags]::Exportable)

    try {
        if ($certificate.Subject -ne $ExpectedSubject) { throw "Certificate subject mismatch. Expected '$ExpectedSubject', actual '$($certificate.Subject)'." }
        if ($certificate.Thumbprint -ne $ExpectedThumbprint) { throw "Certificate thumbprint mismatch. Expected '$ExpectedThumbprint', actual '$($certificate.Thumbprint)'." }
        if (-not $certificate.HasPrivateKey) { throw "Certificate does not include a private key." }

        $basicConstraintsExtension = $certificate.Extensions | Where-Object { $_.Oid.Value -eq "2.5.29.19" } | Select-Object -First 1
        if ($basicConstraintsExtension -eq $null) { throw "Certificate is missing the basic constraints extension." }

        $enhancedKeyUsageExtension = $certificate.Extensions | Where-Object { $_.Oid.Value -eq "2.5.29.37" } | Select-Object -First 1
        if ($enhancedKeyUsageExtension -eq $null -or $enhancedKeyUsageExtension.Format($true) -notmatch "Code Signing") { throw "Certificate is missing the Code Signing enhanced key usage." }
    }
    finally {
        $certificate.Dispose()
    }
}

$resolvedProjectDirectory = Resolve-Path -LiteralPath $ProjectDirectory
$packagedProjectFile = Get-PackagedProjectFile -SearchDirectory $resolvedProjectDirectory.Path -ExplicitProjectFile $ProjectFile
$applicationProjectDirectory = $packagedProjectFile.DirectoryName
$manifestPath = Join-Path $applicationProjectDirectory "Package.appxmanifest"
if (-not (Test-Path -LiteralPath $manifestPath)) { throw "Package.appxmanifest was not found next to '$($packagedProjectFile.FullName)'." }

if ([string]::IsNullOrWhiteSpace($ReservedName)) {
    $ReservedName = ($PackageIdentityName -split "\.")[-1]
}

if ([string]::IsNullOrWhiteSpace($CertificateFileName)) {
    $CertificateFileName = "$([System.IO.Path]::GetFileNameWithoutExtension($packagedProjectFile.Name))_StoreKey.pfx"
}

$manifestDocument = [System.Xml.XmlDocument]::new()
$manifestDocument.PreserveWhitespace = $true
$manifestDocument.Load($manifestPath)
$manifestNamespaceManager = Get-ManifestNamespaceManager -ManifestDocument $manifestDocument

$identityElement = $manifestDocument.SelectSingleNode("/manifest:Package/manifest:Identity", $manifestNamespaceManager)
if ($identityElement -eq $null) { throw "Package.appxmanifest does not contain Package/Identity." }
$identityElement.SetAttribute("Name", $PackageIdentityName)
$identityElement.SetAttribute("Publisher", $Publisher)

$propertiesElement = $manifestDocument.SelectSingleNode("/manifest:Package/manifest:Properties", $manifestNamespaceManager)
if ($propertiesElement -eq $null) { throw "Package.appxmanifest does not contain Package/Properties." }
[void](Set-ChildElementText $manifestDocument $propertiesElement "PublisherDisplayName" "http://schemas.microsoft.com/appx/manifest/foundation/windows10" $PublisherDisplayName)
Save-XmlDocument $manifestDocument $manifestPath -PreserveFormatting

$localeCodes = Get-SupportedLocaleCodes -ApplicationProjectDirectory $applicationProjectDirectory -ManifestDocument $manifestDocument -ManifestNamespaceManager $manifestNamespaceManager
$storeAssociationPath = Join-Path $applicationProjectDirectory "Package.StoreAssociation.xml"
$storeAssociationDocument = New-StoreAssociationDocument `
    -PackageIdentityNameValue $PackageIdentityName `
    -PublisherValue $Publisher `
    -PublisherDisplayNameValue $PublisherDisplayName `
    -StoreIdValue $StoreId `
    -ReservedNameValue $ReservedName `
    -DeveloperAccountTypeValue $DeveloperAccountType `
    -LocaleCodes $localeCodes
Save-XmlDocument $storeAssociationDocument $storeAssociationPath

$certificatePath = Join-Path $applicationProjectDirectory $CertificateFileName
$certificateThumbprint = New-NoPasswordCodeSigningCertificate -CertificatePath $certificatePath -CertificateSubject $Publisher -CertificateValidityYears $CertificateYears
Test-NoPasswordCodeSigningCertificate -CertificatePath $certificatePath -ExpectedSubject $Publisher -ExpectedThumbprint $certificateThumbprint

$projectUserFilePath = "$($packagedProjectFile.FullName).user"
$removedFromProjectFile = Remove-SigningPropertiesFromProjectFile -ProjectFilePath $packagedProjectFile.FullName
Update-ProjectUserFile -ProjectUserFilePath $projectUserFilePath -CertificateFileNameValue $CertificateFileName -CertificateThumbprint $certificateThumbprint

[PSCustomObject]@{
    ProjectFile = $packagedProjectFile.FullName
    ManifestPath = $manifestPath
    StoreAssociationPath = $storeAssociationPath
    CertificatePath = $certificatePath
    CertificateThumbprint = $certificateThumbprint
    ProjectUserFilePath = $projectUserFilePath
    RemovedSigningPropertiesFromProjectFile = $removedFromProjectFile
    Locales = $localeCodes -join ", "
} | Format-List
