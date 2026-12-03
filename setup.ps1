# Generate the Android platform scaffold inside this clone.
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$android = Join-Path $root 'android'
$utf8 = New-Object System.Text.UTF8Encoding($false)
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw 'Flutter not found. Add Flutter SDK bin to PATH.'
}
if (-not (Test-Path $android)) {
    $temp = Join-Path ([IO.Path]::GetTempPath()) ('khatoon_scaffold_' + [Guid]::NewGuid().ToString('N'))
    try {
        flutter create --platforms=android --android-language=java --org ir.khatoon --project-name khatoon_table_studio --no-pub "$temp"
        if ($LASTEXITCODE -ne 0) { throw 'flutter create failed' }
        Copy-Item (Join-Path $temp 'android') -Destination $root -Recurse
        Copy-Item (Join-Path $temp '.metadata') -Destination $root -Force
    } finally {
        if (Test-Path $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
    }
}
$native = Join-Path $root 'android\app\src\main\java\ir\khatoon\khatoon_table_studio'
New-Item -ItemType Directory -Force $native | Out-Null
Copy-Item (Join-Path $root 'native\*.java') -Destination $native -Force

$kts = Join-Path $root 'android\app\build.gradle.kts'
$groovy = Join-Path $root 'android\app\build.gradle'
if (Test-Path $kts) {
    $g = [IO.File]::ReadAllText($kts)
    $g = $g -replace 'minSdk\s*=\s*[^\r\n]+', 'minSdk = 29'
    if ($g -notmatch 'androidx\.media3:media3-transformer:') {
        $g += @'

dependencies {
    implementation("androidx.media3:media3-transformer:1.5.1")
    implementation("androidx.media3:media3-effect:1.5.1")
}
'@
    }
    [IO.File]::WriteAllText($kts,$g,$utf8)
} elseif (Test-Path $groovy) {
    $g = [IO.File]::ReadAllText($groovy)
    $g = $g -replace 'minSdkVersion\s+[^\r\n]+','minSdkVersion 29' -replace 'minSdk\s*=\s*[^\r\n]+','minSdk = 29'
    if ($g -notmatch 'androidx\.media3:media3-transformer:') {
        $g += @'

dependencies {
    implementation 'androidx.media3:media3-transformer:1.5.1'
    implementation 'androidx.media3:media3-effect:1.5.1'
}
'@
    }
    [IO.File]::WriteAllText($groovy,$g,$utf8)
} else { throw 'App Gradle file missing' }

$manifest = Join-Path $root 'android\app\src\main\AndroidManifest.xml'
$m = [IO.File]::ReadAllText($manifest)
if ($m -notmatch 'android\.permission\.INTERNET') {
    $m = $m -replace '<application','<uses-permission android:name="android.permission.INTERNET" />
    <application'
    [IO.File]::WriteAllText($manifest,$m,$utf8)
}
Push-Location $root
try {
    flutter pub get
    if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }
} finally { Pop-Location }
Write-Host "Open this directory in Android Studio: $root"
