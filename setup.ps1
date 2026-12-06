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
# Verify that every native file was copied, including updated bridge methods.
foreach ($source in (Get-ChildItem (Join-Path $root 'native') -Filter '*.java' -File)) {
    $target = Join-Path $native $source.Name
    if (!(Test-Path -LiteralPath $target) -or
        (Get-FileHash -LiteralPath $source.FullName).Hash -ne (Get-FileHash -LiteralPath $target).Hash) {
        throw "Native source synchronization failed: $($source.Name)"
    }
}
$activityFile = Join-Path $native 'MainActivity.java'
$activitySource = [IO.File]::ReadAllText($activityFile)
if ($activitySource -notmatch 'case "bridgeInfo"' -or $activitySource -notmatch 'case "previewSound"' -or $activitySource -notmatch 'case "projectDirectory"') {
    throw 'Native bridge source is outdated.'
}

$kts = Join-Path $root 'android\app\build.gradle.kts'
$groovy = Join-Path $root 'android\app\build.gradle'
Copy-Item (Join-Path $root 'native\jni-keep.pro') -Destination (Join-Path $root 'android\app\khatoon-jni-keep.pro') -Force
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
    if ($g -notmatch 'com\.microsoft\.onnxruntime:onnxruntime-android:') {
        $g += @'

dependencies {
    implementation("com.microsoft.onnxruntime:onnxruntime-android:1.22.0")
}
'@
    }
    # Disable R8 in the experimental release until both JNI engines have
    # been device-tested. Preserve explicit keep rules for future shrinking.
    if ($g -notmatch 'KHATOON_JNI_SAFE_RELEASE') {
        $g += @'

android {
    buildTypes {
        getByName("release") {
            // KHATOON_JNI_SAFE_RELEASE
            isMinifyEnabled = false
            isShrinkResources = false
            proguardFiles("khatoon-jni-keep.pro")
        }
    }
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
    if ($g -notmatch 'com\.microsoft\.onnxruntime:onnxruntime-android:') {
        $g += @'

dependencies {
    implementation 'com.microsoft.onnxruntime:onnxruntime-android:1.22.0'
}
'@
    }
    if ($g -notmatch 'KHATOON_JNI_SAFE_RELEASE') {
        $g += @'

android {
    buildTypes {
        release {
            // KHATOON_JNI_SAFE_RELEASE
            minifyEnabled false
            shrinkResources false
            proguardFiles 'khatoon-jni-keep.pro'
        }
    }
}
'@
    }
    [IO.File]::WriteAllText($groovy,$g,$utf8)
} else { throw 'App Gradle file missing' }

# A local Android Studio project may have a different namespace. A relative
# .MainActivity can then launch the empty Flutter template, not our bridge.
$manifest = Join-Path $root 'android\app\src\main\AndroidManifest.xml'
$doc = New-Object System.Xml.XmlDocument
$doc.PreserveWhitespace = $true
$doc.Load($manifest)
$androidNs = 'http://schemas.android.com/apk/res/android'
$ns = New-Object System.Xml.XmlNamespaceManager($doc.NameTable)
$ns.AddNamespace('android', $androidNs)
$launchers = @($doc.SelectNodes('/manifest/application/activity[intent-filter[action[@android:name="android.intent.action.MAIN"] and category[@android:name="android.intent.category.LAUNCHER"]]]', $ns))
if ($launchers.Count -ne 1) {
    throw "Expected one launcher activity, found $($launchers.Count). Inspect $manifest"
}
$launcher = $launchers[0]
$before = $launcher.GetAttribute('name', $androidNs)
$bridgeActivity = 'ir.khatoon.khatoon_table_studio.MainActivity'
[void]$launcher.SetAttribute('name', $androidNs, $bridgeActivity)
if (!$doc.SelectSingleNode('/manifest/uses-permission[@android:name="android.permission.INTERNET"]', $ns)) {
    $permission = $doc.CreateElement('uses-permission')
    [void]$permission.SetAttribute('name', $androidNs, 'android.permission.INTERNET')
    [void]$doc.DocumentElement.InsertBefore($permission, $doc.SelectSingleNode('/manifest/application'))
}
$doc.Save($manifest)
Write-Host "Launcher: $before -> $bridgeActivity"
Write-Host 'JNI compatibility: release minification and resource shrinking disabled; keep rules installed.'
Write-Host 'Native bridge verified: previewSound, bridgeInfo, projectDirectory (v0.5.9)'
Push-Location $root
try {
    flutter pub get
    if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }
} finally { Pop-Location }
Write-Host "Open this directory in Android Studio: $root"
