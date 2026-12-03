param([string]$Package="",[string]$Serial="",[switch]$DownloadOnly,[switch]$FastOnly)
$ErrorActionPreference="Stop"
$root=Join-Path $PSScriptRoot "models"
New-Item -ItemType Directory -Force $root | Out-Null
$models=@(
 @{Name="pp-mobileseg-base.onnx";Url="https://huggingface.co/srom5/pp-mobileseg-base-ade20k-onnx/resolve/main/pp-mobileseg-base.onnx";Sha256="7ce5e6dd5ca4496bab5b995dc14b6c5218d48f75c0abbb5c90093473614c033f"},
 @{Name="depth-anything-v2-small-q8.onnx";Url="https://huggingface.co/onnx-community/depth-anything-v2-small/resolve/main/onnx/model_quantized.onnx";Sha256="fcf51f1b230362b28690bb9d1809bf0431f29cad20534e3f589bd7285547f20d"}
)
if($FastOnly){$models=@($models | Where-Object {$_.Name -eq 'pp-mobileseg-base.onnx'})}
foreach($m in $models){
 $dest=Join-Path $root $m.Name
 if(Test-Path $dest){
  if((Get-FileHash $dest -Algorithm SHA256).Hash -ne $m.Sha256){throw "Checksum mismatch: $dest. Remove only this file and retry."}
 }else{
  $part="$dest.part"
  & curl.exe -L --fail --retry 5 --retry-all-errors --retry-delay 2 --connect-timeout 30 -C - -o $part $m.Url
  if($LASTEXITCODE -ne 0){throw "Download failed: $($m.Name)"}
  if((Get-FileHash $part -Algorithm SHA256).Hash -ne $m.Sha256){throw "Checksum mismatch: $part. Remove only this file and retry."}
  Move-Item -Force $part $dest
 }
 Write-Host "Model ready: $dest"
}
if($DownloadOnly){return}
$adb=Join-Path $env:LOCALAPPDATA "Android\Sdk\platform-tools\adb.exe"
if(!(Test-Path $adb)){$adb=(Get-Command adb -ErrorAction Stop).Source}
if(!$Serial){$Serial=$env:ANDROID_SERIAL}
$devices=@(& $adb devices | ForEach-Object {if($_ -match '^(\S+)\s+device\s*$'){$Matches[1]}})
if($LASTEXITCODE -ne 0){throw "ADB devices failed"}
if($Serial -and $devices -notcontains $Serial){Write-Host "Ignoring stale ANDROID_SERIAL: $Serial";$Serial=""}
if(!$Serial){
 $physical=@($devices | Where-Object {$_ -notlike 'emulator-*'})
 if($physical.Count -eq 1){$Serial=$physical[0]}
 elseif($devices.Count -eq 1){$Serial=$devices[0]}
 else{throw "Choose one device: adb devices -l; use -Serial with its full ID"}
}
if(!$Package){
 $file=Join-Path $PSScriptRoot "android\app\build.gradle.kts"
 if(!(Test-Path $file)){$file=Join-Path $PSScriptRoot "android\app\build.gradle"}
 if(Test-Path $file){
  $raw=Get-Content $file -Raw
  $match=[regex]::Match($raw,'applicationId\s*(?:=\s*)?["'']([^"'']+)["'']')
  if($match.Success){$Package=$match.Groups[1].Value}
 }
}
if(!$Package){throw "Use -Package with the installed applicationId"}
$installed=@(& $adb -s $Serial shell pm path $Package)
if($LASTEXITCODE -ne 0 -or !($installed -match '^package:')){throw "Package not installed on $Serial : $Package. Install APK first or specify -Package."}
Write-Host "Device: $Serial | Package: $Package"
$remote="/sdcard/Android/data/$Package/files/models"
& $adb -s $Serial shell mkdir -p $remote
if($LASTEXITCODE -ne 0){throw "Open the app first, then retry"}
foreach($m in $models){
 & $adb -s $Serial push (Join-Path $root $m.Name) "$remote/$($m.Name)"
 if($LASTEXITCODE -ne 0){throw "ADB transfer failed: $($m.Name)"}
}
Write-Host "Vision models copied. Runtime analysis is offline."
