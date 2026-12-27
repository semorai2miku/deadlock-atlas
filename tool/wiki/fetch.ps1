# One manual, rate-limited MediaWiki snapshot for the Chinese offline guide.
# Raw pages stay in the working directory. Only reviewed notes and data ship.
[CmdletBinding()]
param([string] $Output = (Join-Path $PSScriptRoot '..\..\build\wiki'))
$ErrorActionPreference = 'Stop'
$directory = (New-Item -ItemType Directory -Path $Output -Force).FullName
$endpoint = 'https://deadlock.wiki/api.php?action=query&format=json&formatversion=2&prop=revisions&rvprop=ids%7Ctimestamp%7Ccontent&rvslots=main&redirects=1&maxlag=5&titles='
$version = & (Join-Path $PSScriptRoot '..\release_version.ps1')
$agent = "DeadlockAtlas/$($version.ToString(3)) (noncommercial Chinese offline reference; github.com/semorai2miku)"
$articles = [ordered]@{}
function Get-WikiPages([string[]] $Titles) {
    $url = $endpoint + [Uri]::EscapeDataString(($Titles -join '|'))
    for ($attempt=0; $attempt -lt 4; $attempt++) {
        try {
            $response = Invoke-RestMethod -Uri $url -UserAgent $agent -TimeoutSec 45
            if ($response.error) { throw $response.error.info }
            if (!$response.query.pages) { throw 'No pages returned.' }
            break
        } catch {
            if ($attempt -eq 3) { throw }
            Start-Sleep -Seconds (5 * ($attempt + 1))
        }
    }
    $aliases = @{}
    foreach ($alias in @($response.query.normalized) + @($response.query.redirects)) {
        if ($alias) { $aliases[$alias.from] = $alias.to }
    }
    foreach ($title in $Titles) {
        $key = $title
        for ($hop=0; $hop -lt 6 -and $aliases.ContainsKey($key); $hop++) {
            $key = $aliases[$key]
        }
        $page = $response.query.pages | Where-Object { $_.title -eq $key } | Select-Object -First 1
        if (!$page -or $page.missing -or !$page.revisions) {
            Write-Warning "No published article for $title"
            continue
        }
        $revision = $page.revisions[0]
        $articles[$title] = [ordered]@{
            title=$page.title; revision=$revision.revid; time=$revision.timestamp
            text=$revision.slots.main.content
        }
    }
}
Get-WikiPages @('Data:HeroData.json','Data:ItemData.json','Data:AbilityCards.json','Data:ItemCards.json')
$heroes = $articles['Data:HeroData.json'].text | ConvertFrom-Json -AsHashtable -Depth 80
$items = $articles['Data:ItemData.json'].text | ConvertFrom-Json -AsHashtable -Depth 80
$titles = @(
    foreach ($hero in $heroes.Values) {
        if ($hero.IsSelectable -and !$hero.IsDisabled -and $hero.Id -and $hero.Id -notin 46,55) { $hero.Name }
    }
    foreach ($item in $items.Values) {
        if ($item.Name -and $item.Slot -and $item.Tier -and !$item.IsDisabled) { $item.Name }
    }
) | Sort-Object -Unique
for ($i=0; $i -lt $titles.Count; $i+=18) {
    Start-Sleep -Milliseconds 1250
    $end = [Math]::Min($titles.Count-1, $i+17)
    Get-WikiPages $titles[$i..$end]
    Write-Output "Read $($end + 1)/$($titles.Count) titles"
}
$file = Join-Path $directory 'snapshot.json'
[IO.File]::WriteAllText($file, ($articles | ConvertTo-Json -Depth 6 -Compress))
$revisions = [ordered]@{}
foreach ($title in $articles.Keys) { $revisions[$title] = $articles[$title].revision }
[IO.File]::WriteAllText((Join-Path $directory 'revisions.json'), ($revisions | ConvertTo-Json))
Write-Output "Wrote $($articles.Count) records to $file"
