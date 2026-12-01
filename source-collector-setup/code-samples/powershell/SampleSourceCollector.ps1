#Requires -Version 7.0
<#
.SYNOPSIS
    Sample Varibill Source Collector: posts dummy Unrated and Rated records to the Source Collector API.

.DESCRIPTION
    Reference sample only. Every parameter is read as text, because Varibill passes all values as text.
    Example:
      pwsh -f SampleSourceCollector.ps1 -RowCount 10 -IdentifierPrefix Demo -SendUnrated True -SendRated True -VerboseOutput False `
        -TenantKey <guid> -SourceCollectorKey <guid> -SourceCollectorSecret <secret> `
        -SourceCollectorPath /varibill/ -SourceCollectorAPI https://stagingsc.varibill.com/
#>
param (
    # Varibill parameters
    [string]$SourceCollectorAPI,
    [string]$TenantKey,
    [string]$SourceCollectorKey,
    [string]$SourceCollectorSecret,
    [string]$SourceCollectorPath,   # accepted but not used: this sample writes no files

    # Sample parameters
    [string]$RowCount,
    [string]$IdentifierPrefix,
    [string]$SendUnrated,
    [string]$SendRated,
    [string]$VerboseOutput
)

$ErrorActionPreference = 'Stop'

function Write-Detail([string]$Message) {
    if ($script:Verbose) { Write-Host $Message }
}

function Send-Records([string]$Endpoint, [object[]]$Records) {
    $uri = $SourceCollectorAPI.TrimEnd('/') + '/api/v1/SourceCollectors/' + $Endpoint
    $pair = "${TenantKey}#${SourceCollectorKey}:${SourceCollectorSecret}"
    $headers = @{ Authorization = 'Basic ' + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($pair)) }
    # Pipe the records in: -AsArray keeps a single record as an array, as the API requires
    $body = $Records | ConvertTo-Json -AsArray -Depth 3

    Write-Detail "Posting $($Records.Count) $Endpoint record(s) to $uri"
    try {
        # -MaximumRedirection 0: don't follow redirects. The records would go elsewhere, or be dropped
        # while the answer is still 200. A redirect then raises MaximumRedirectExceeded (caught below).
        $response = Invoke-WebRequest -Uri $uri -Method Post -Headers $headers -ContentType 'application/json' `
            -Body $body -SkipHttpErrorCheck -MaximumRedirection 0
    }
    catch {
        if ($_.FullyQualifiedErrorId -like 'MaximumRedirectExceeded*') {
            Write-Host "$Endpoint post failed: the API answered with a redirect, which this sample does not follow."
        }
        else {
            Write-Host "$Endpoint post failed: $($_.Exception.Message)"
        }
        return $false
    }

    Write-Host "$Endpoint response: HTTP $($response.StatusCode)"
    Write-Host $response.Content
    return ($response.StatusCode -ge 200 -and $response.StatusCode -lt 300)
}

# ---------------------------------------------------------------------------
# Step 1: read the parameters
# The sample can run without a parameter schema, so it checks RowCount itself before sending
# anything. The other values only need converting and defaults.
# ---------------------------------------------------------------------------
if (-not ($SourceCollectorAPI -and $TenantKey -and $SourceCollectorKey -and $SourceCollectorSecret)) {
    Write-Host 'SourceCollectorAPI, TenantKey, SourceCollectorKey and SourceCollectorSecret are required.'
    exit 1
}

$maxRows = 50000   # the API accepts at most 50,000 records per request
$rowText = "$RowCount".Trim()
if (-not $rowText) { $rowText = '10' }
# Digits only, at most 5 of them (so [int] can't overflow), then the range
if ($rowText -notmatch '^[0-9]{1,5}$' -or [int]$rowText -lt 1 -or [int]$rowText -gt $maxRows) {
    Write-Host "RowCount must be a whole number from 1 to $maxRows."
    exit 1
}
$rows = [int]$rowText
$prefix = if ($IdentifierPrefix) { $IdentifierPrefix } else { 'Demo' }
$doUnrated = $SendUnrated -ne 'False'       # empty = True (-ne and -eq ignore case)
$doRated = $SendRated -ne 'False'           # empty = True
$script:Verbose = $VerboseOutput -eq 'True' # empty = False

$lastSeenDate = [DateTime]::UtcNow.ToString('yyyy-MM-dd') + 'T00:00:00'
Write-Detail "RowCount=$rows IdentifierPrefix=$prefix SendUnrated=$doUnrated SendRated=$doRated LastSeenDate=$lastSeenDate"

$ok = $true

# ---------------------------------------------------------------------------
# Step 2: create and post the Unrated records
# ---------------------------------------------------------------------------
if ($doUnrated) {
    $unrated = foreach ($i in 1..$rows) {
        [ordered]@{
            ClientIdentifier  = "${prefix}Client$i"
            ProductIdentifier = "${prefix}Prod$i"
            RecordIdentifier  = "Rec$i"
            UniqueIdentifier  = "UID$i"
            LastSeenDate      = $lastSeenDate
            Quantity          = $i
            Tag               = "Sample record $i"
        }
    }
    $ok = (Send-Records 'Unrated' @($unrated)) -and $ok
}

# ---------------------------------------------------------------------------
# Step 3: create and post the Rated records
# ---------------------------------------------------------------------------
if ($doRated) {
    $rated = foreach ($i in 1..$rows) {
        [ordered]@{
            ClientIdentifier  = "${prefix}Client$i"
            ProductIdentifier = "${prefix}Prod$i"
            RecordIdentifier  = "Rec$i"
            UniqueIdentifier  = "UID$i"
            LastSeenDate      = $lastSeenDate
            Quantity          = $i
            Total             = $i * 2
            Cost              = $i * 1.5
            Tag               = "Sample record $i"
        }
    }
    $ok = (Send-Records 'Rated' @($rated)) -and $ok
}

# ---------------------------------------------------------------------------
# Step 4: report the result
# ---------------------------------------------------------------------------
if ($ok) {
    Write-Host 'Completed successfully.'
    exit 0
}
Write-Host 'Completed with errors.'
exit 1
