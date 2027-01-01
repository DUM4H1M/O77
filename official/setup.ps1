# Builds the official pack test server in its own folder, with its own database. Run it with setup-official.cmd.
# It never touches the O77 or O77-OPX folders or their databases, and it can be run again after a failure.
# Works in Windows PowerShell 5.1. Keep this file ASCII.
param(
    [string]$Target = (Join-Path $env:USERPROFILE 'O77-OFFICIAL'),
    [string]$MariaDb = '',
    [string]$ServerZip = ''
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$Sources = Get-Content -Raw (Join-Path $Here 'sources.json') | ConvertFrom-Json

function Step($text) { Write-Host ''; Write-Host "== $text" -ForegroundColor Cyan }
function Save($path, $text) { [IO.File]::WriteAllText($path, $text, (New-Object Text.UTF8Encoding $false)) }

function Install-Server {
    Step "Open//77 server $($Sources.server.version)"
    $manifest = Join-Path $Target 'package-manifest.json'
    if (Test-Path $manifest) {
        $have = (Get-Content -Raw $manifest | ConvertFrom-Json).version
        if ($have -ne $Sources.server.version) { throw "$Target already holds server $have. Rename that folder and run this again." }
        Write-Host 'Already there.'
        return
    }
    if ((Test-Path $Target) -and (Get-ChildItem -Force $Target | Select-Object -First 1)) {
        throw "$Target exists but is not finished or is something else. Rename that folder and run this again."
    }
    $zip = $ServerZip
    if (-not $zip) {
        $zip = Join-Path ([IO.Path]::GetTempPath()) 'o77-official-server.zip'
        Write-Host 'Downloading (about 45 MB)...'
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -UseBasicParsing -Uri $Sources.server.url -OutFile $zip
    }
    if ((Get-FileHash -Algorithm SHA256 $zip).Hash -ne $Sources.server.sha256) { throw 'The server download is damaged. Run this again.' }
    # Unpack beside the target, then rename, so a half-unpacked server is never mistaken for a whole one.
    $partial = "$Target.partial-$PID"
    Expand-Archive -Path $zip -DestinationPath $partial
    if (Test-Path $Target) { Remove-Item $Target }   # only an empty folder gets here
    Move-Item $partial $Target
    Write-Host 'Done.'
}

function Install-Resources {
    Step 'Official roleplay pack'
    # The exact version that was tested, not whatever is newest today.
    $pack = Join-Path $Target 'pack-download'
    if (-not (Test-Path (Join-Path $pack '.git'))) {
        & git -c core.autocrlf=false clone --quiet --config core.autocrlf=false $Sources.pack.repository $pack
        if ($LASTEXITCODE -ne 0) { throw 'Could not download the pack. Check the internet connection and run this again.' }
    }
    & git -C $pack -c advice.detachedHead=false checkout --quiet --force $Sources.pack.commit
    if ($LASTEXITCODE -ne 0) { throw 'Could not select the tested version of the pack.' }

    # Only what server.jsonc loads and the server download lacks. Replaced as a whole every time.
    $resources = Join-Path $Target 'resources'
    $own = Join-Path $resources 'official'
    if (Test-Path $own) { Remove-Item -Recurse -Force $own }
    $installed = @(Get-ChildItem -Recurse -Filter 'open77.lua' $resources | ForEach-Object { $_.Directory.Name })
    New-Item -ItemType Directory $own | Out-Null
    $config = (Get-Content -Raw (Join-Path $Here 'server.jsonc')) -replace '("(?:\\.|[^"\\])*")|//[^\r\n]*', '$1'
    $copied = 0
    foreach ($name in ($config | ConvertFrom-Json).resources.load) {
        if ($installed -contains $name) { continue }
        $from = 'rp', 'system' | ForEach-Object { Join-Path (Join-Path $pack $_) $name } | Where-Object { Test-Path $_ } | Select-Object -First 1
        if (-not $from) { throw "$name is neither in the server nor in the pack." }
        Copy-Item -Recurse $from (Join-Path $own $name)
        $copied++
    }
    Write-Host "  $copied parts copied."

    Step 'Our fixes'
    # Kept to what stops a player from getting in. Each one has its reason in patches.json.
    foreach ($patch in (Get-Content -Raw (Join-Path $Here 'patches.json') | ConvertFrom-Json)) {
        $file = Join-Path $own $patch.file
        $text = [IO.File]::ReadAllText($file).Replace("`r`n", "`n")
        $first = $text.IndexOf($patch.find, [StringComparison]::Ordinal)
        if ($first -lt 0 -or $text.IndexOf($patch.find, $first + 1, [StringComparison]::Ordinal) -ge 0) {
            throw "$($patch.file) is not the version this fix was made for: $($patch.why)"
        }
        Save $file ($text.Replace($patch.find, $patch.replace))
        Write-Host "  $($patch.file): $($patch.why)"
    }
}

function Install-Settings {
    Step 'Settings'
    foreach ($name in 'server.jsonc', 'start-official.cmd') { Copy-Item -Force (Join-Path $Here $name) (Join-Path $Target $name) }
    $acl = Join-Path $Target 'acl.jsonc'
    if (-not (Test-Path $acl)) { Copy-Item (Join-Path $Here 'acl.example.jsonc') $acl }
    Write-Host 'Done.'
}

function Find-MariaDb {
    if ($MariaDb) { return $MariaDb }
    $onPath = Get-Command mariadb.exe -ErrorAction SilentlyContinue
    if ($onPath) { return $onPath.Source }
    $found = Get-ChildItem -Path (Join-Path $env:ProgramFiles 'MariaDB*\bin\mariadb.exe') -ErrorAction SilentlyContinue | Select-Object -Last 1
    if (-not $found) { throw 'MariaDB was not found in Program Files. Is it installed on this PC?' }
    return $found.FullName
}

function Invoke-Sql($client, $user, $password, $sql, $database) {
    $env:MYSQL_PWD = $password
    try {
        # Root logs in the plain way ("mariadb -u root -p"): its account may exist for "localhost" only.
        $arguments = @("--user=$user")
        if ($database) { $arguments += '--protocol=TCP', '--host=127.0.0.1', '--port=3306', $database }
        $sql | & $client @arguments | Out-Host
        return ($LASTEXITCODE -eq 0)
    } finally { Remove-Item Env:MYSQL_PWD }
}

function Install-Database {
    Step 'Database open77_official'
    $envFile = Join-Path $Target 'server.env'
    if (Test-Path $envFile) { Write-Host 'Already set up.'; return }
    $client = Find-MariaDb
    # Letters and digits only, so that neither SQL nor the connection string needs escaping.
    $bytes = New-Object byte[] 16
    $random = [Security.Cryptography.RandomNumberGenerator]::Create()
    $random.GetBytes($bytes)
    $password = ($bytes | ForEach-Object { $_.ToString('x2') }) -join ''
    $sql = @(
        'CREATE DATABASE IF NOT EXISTS open77_official CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;'
        "CREATE USER IF NOT EXISTS 'open77_official'@'127.0.0.1' IDENTIFIED BY '$password';"
        "ALTER USER 'open77_official'@'127.0.0.1' IDENTIFIED BY '$password';"
        "GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, INDEX ON open77_official.* TO 'open77_official'@'127.0.0.1';"
    ) -join "`n"

    Write-Host 'Type the MariaDB ROOT password (the one you chose in the MariaDB installer).'
    Write-Host 'It is used once, on this PC, and not saved.'
    $done = $false
    foreach ($try in 1..3) {
        $secure = Read-Host 'Root password' -AsSecureString
        $root = (New-Object Net.NetworkCredential('', $secure)).Password
        if (Invoke-Sql $client 'root' $root $sql '') { $done = $true; break }
        Write-Host 'That did not work. Try again.' -ForegroundColor Yellow
    }
    if (-not $done) { throw 'The database could not be created. The message above says why.' }
    if (-not (Invoke-Sql $client 'open77_official' $password 'SELECT 1;' 'open77_official')) { throw 'The new database login does not work.' }
    Save $envFile "OP77_DATABASE_CONNECTION=Server=127.0.0.1;Port=3306;Database=open77_official;User ID=open77_official;Password=$password`r`n"
    Write-Host 'Done.'
}

try {
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) { throw 'Git was not found.' }
    Install-Server
    Install-Resources
    Install-Settings
    Install-Database
    Write-Host ''
    Write-Host 'READY. Close any other O77 server, then start this one:' -ForegroundColor Green
    Write-Host "  $(Join-Path $Target 'start-official.cmd')"
    exit 0
} catch {
    Write-Host ''
    Write-Host "STOPPED: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host 'Nothing in the O77 and O77-OPX folders was changed.'
    exit 1
}
