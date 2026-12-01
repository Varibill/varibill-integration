#Requires -Version 7.0
<#
.SYNOPSIS
    Sample Varibill Source Collector using the Varibill.SourceCollector.Core module:
    posts dummy Unrated and Rated records to the Source Collector API.

.DESCRIPTION
    Reference sample only. Every parameter is read as text, because Varibill passes all values as text.
    The module writes the records to .rdy files under SourceCollectorPath, posts them, renames posted
    files to .json and saves each API response in the log folder.
    Example:
      pwsh -f SampleSourceCollectorWithCoreModule.ps1 -RowCount 10 -IdentifierPrefix Demo -SendUnrated True -SendRated True -VerboseOutput False `
        -MaxRecordsPerFile 10000 -InterimData False -DeleteFileDays 62 `
        -TenantKey <guid> -SourceCollectorKey <guid> -SourceCollectorSecret <secret> `
        -SourceCollectorPath /varibill/ -SourceCollectorAPI https://stagingsc.varibill.com/
#>
param (
    # Varibill parameters
    [string]$SourceCollectorAPI,
    [string]$TenantKey,
    [string]$SourceCollectorKey,
    [string]$SourceCollectorSecret,
    [string]$SourceCollectorPath,   # working folder; empty = the module's default temp folder

    # Sample parameters
    [string]$RowCount,
    [string]$IdentifierPrefix,
    [string]$SendUnrated,
    [string]$SendRated,
    [string]$VerboseOutput,

    # Module options (Varibill.SourceCollector.Core)
    [string]$MaxRecordsPerFile,     # records per .rdy file / per API request; empty = module default (10000)
    [string]$InterimData,           # True = records are marked as interim (stored, never billed); empty = False
    [string]$DeleteFileDays         # delete working files older than this many days; empty = no clean-up
)

$ErrorActionPreference = 'Stop'

function Show-Responses([string]$WorkingFolder, [datetime]$Since) {
    # The module saves each API response as a .json file in <working folder>/log
    $logFolder = Join-Path $WorkingFolder 'log'
    Get-ChildItem -Path $logFolder -Filter '*.json' -File -ErrorAction SilentlyContinue |
        Where-Object LastWriteTime -ge $Since |
        Sort-Object Name |
        ForEach-Object { Write-Host (Get-Content -Path $_.FullName -Raw).Trim() }
}

# ---------------------------------------------------------------------------
# Step 1: read the parameters, load the module
# The module checks the four required values. The sample can run without a parameter schema,
# so it checks RowCount itself before sending anything. The other values only need converting and defaults.
# ---------------------------------------------------------------------------
$maxRows = 50000   # the same limit as the other samples: the API's maximum records per request
$rowText = "$RowCount".Trim()
if (-not $rowText) { $rowText = '10' }
# Digits only, at most 5 of them (so [int] can't overflow), then the range
if ($rowText -notmatch '^[0-9]{1,5}$' -or [int]$rowText -lt 1 -or [int]$rowText -gt $maxRows) {
    Write-Host "RowCount must be a whole number from 1 to $maxRows."
    exit 1
}
$rows = [int]$rowText
$prefix = if ($IdentifierPrefix) { $IdentifierPrefix } else { 'Demo' }
$doUnrated = $SendUnrated -ne 'False'      # empty = True (-ne and -eq ignore case)
$doRated = $SendRated -ne 'False'          # empty = True
$VerbosePreference = if ($VerboseOutput -eq 'True') { 'Continue' } else { 'SilentlyContinue' }

# The Varibill runtime images already include the module; on other machines install it once
if (-not (Get-Module -ListAvailable -Name Varibill.SourceCollector.Core -Verbose:$false)) {
    Write-Host 'Installing Varibill.SourceCollector.Core from the PowerShell Gallery...'
    Install-Module -Name Varibill.SourceCollector.Core -Scope CurrentUser -Force
}
Import-Module -Name Varibill.SourceCollector.Core -Verbose:$false

# Settings shared by the Unrated and Rated data objects (every option New-UnratedSourceData / New-RatedSourceData offers)
$coreSettings = @{
    SourceCollectorAPI    = $SourceCollectorAPI
    TenantKey             = $TenantKey
    SourceCollectorKey    = $SourceCollectorKey
    SourceCollectorSecret = $SourceCollectorSecret
    InterimData           = $InterimData -eq 'True'   # switch: adds the InterimData header to every request
}
# Optional settings: pass them only when set, so the module defaults apply otherwise
if ($SourceCollectorPath) { $coreSettings.SourceCollectorPath = $SourceCollectorPath }
if ($MaxRecordsPerFile) { $coreSettings.MaxRecordsPerFile = [int]$MaxRecordsPerFile }
if ($DeleteFileDays) { $coreSettings.DeleteFileDays = [int]$DeleteFileDays }   # clean-up runs only when this is passed

# Today at midnight UTC, sent without an offset
$lastSeenDate = [datetime]::SpecifyKind([datetime]::UtcNow.Date, [DateTimeKind]::Unspecified)
Write-Verbose "RowCount=$rows IdentifierPrefix=$prefix SendUnrated=$doUnrated SendRated=$doRated LastSeenDate=$($lastSeenDate.ToString('s')) InterimData=$($coreSettings.InterimData) MaxRecordsPerFile='$MaxRecordsPerFile' DeleteFileDays='$DeleteFileDays'"

$ok = $true

# ---------------------------------------------------------------------------
# Step 2: create and post the Unrated records
# ---------------------------------------------------------------------------
if ($doUnrated) {
    $started = Get-Date
    try {
        $unrated = New-UnratedSourceData @coreSettings
        foreach ($i in 1..$rows) {
            # ClientIdentifier, ProductIdentifier, RecordIdentifier, UniqueIdentifier, LastSeenDate, Quantity, Tag
            $unrated.AddUnratedSourceData("${prefix}Client$i", "${prefix}Prod$i", "Rec$i", "UID$i", $lastSeenDate, $i, "Sample record $i")
        }
        # Write the records to .rdy files (at most MaxRecordsPerFile records per file)
        $unrated.SaveData()
        # Clean up old files (if DeleteFileDays is set), then post every .rdy file, including any left from an earlier run
        $unrated.PostSourceData()
        Write-Host "Unrated: $rows record(s) posted."
        Show-Responses $unrated.SourceCollectorPath $started
    }
    catch {
        Write-Host "Unrated post failed: $($_.Exception.Message)"
        $ok = $false
    }
}

# ---------------------------------------------------------------------------
# Step 3: create and post the Rated records
# ---------------------------------------------------------------------------
if ($doRated) {
    $started = Get-Date
    try {
        $rated = New-RatedSourceData @coreSettings
        foreach ($i in 1..$rows) {
            # ClientIdentifier, ProductIdentifier, RecordIdentifier, UniqueIdentifier, LastSeenDate, Quantity, Total, Cost, Tag
            # Note the order: Total comes before Cost
            $rated.AddRatedSourceData("${prefix}Client$i", "${prefix}Prod$i", "Rec$i", "UID$i", $lastSeenDate, $i, $i * 2, $i * 1.5, "Sample record $i")
        }
        # Write the records to .rdy files (at most MaxRecordsPerFile records per file)
        $rated.SaveData()
        # Clean up old files (if DeleteFileDays is set), then post every .rdy file, including any left from an earlier run
        $rated.PostSourceData()
        Write-Host "Rated: $rows record(s) posted."
        Show-Responses $rated.SourceCollectorPath $started
    }
    catch {
        Write-Host "Rated post failed: $($_.Exception.Message)"
        $ok = $false
    }
}

# ---------------------------------------------------------------------------
# Step 4: report the result
# ---------------------------------------------------------------------------
if ($ok) {
    Write-Host 'Completed successfully.'
    exit 0
}
# Files the module saved but could not post stay as .rdy files and are sent again on the next run
Write-Host 'Completed with errors.'
exit 1
