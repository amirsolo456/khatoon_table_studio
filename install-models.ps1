param([string]$Package="ir.khatoon.khatoon_table_studio",[switch]$DownloadOnly)
$ErrorActionPreference="Stop"
$root=Join-Path $PSScriptRoot "models"
New-Item -ItemType Directory -Force $root | Out-Null
$models=@(
 @{Name="ggml-small-q5_1.bin";Url="https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small-q5_1.bin";Min=180000000;Sha1="6fe57ddcfdd1c6b07cdcc73aaf620810ce5fc771"},
 @{Name="Qwen3-1.7B-Q4_K_M.gguf";Url="https://huggingface.co/ggml-org/Qwen3-1.7B-GGUF/resolve/main/Qwen3-1.7B-Q4_K_M.gguf";Min=1200000000;Sha256="d2387ca2dbfee2ffabce7120d3770dadca0b293052bc2f0e138fdc940d9bc7b5"}
)
foreach($m in $models){
 $dest=Join-Path $root $m.Name
 if(!(Test-Path $dest) -or (Get-Item $dest).Length -lt $m.Min){
  $part="$dest.part"
  if($m.Sha256){$part="$dest.ggml-org.part"}
  & curl.exe -L --fail --retry 3 -C - -o $part $m.Url
  if($LASTEXITCODE -ne 0){throw "Download failed: $($m.Name)"}
  if((Get-Item $part).Length -lt $m.Min){throw "Incomplete model"}
  if($m.Sha256 -and (Get-FileHash $part -Algorithm SHA256).Hash -ne $m.Sha256){throw "Qwen checksum mismatch; remove $part and retry"}
  Move-Item -Force $part $dest
 }
 if($m.Sha1 -and (Get-FileHash $dest -Algorithm SHA1).Hash -ne $m.Sha1){throw "Whisper checksum mismatch; remove file and retry"}
 if($m.Sha256 -and (Get-FileHash $dest -Algorithm SHA256).Hash -ne $m.Sha256){throw "Qwen checksum mismatch; remove $dest and retry"}
 Write-Host "Model ready: $dest"
}
if($DownloadOnly){return}
$adb=Join-Path $env:LOCALAPPDATA "Android\Sdk\platform-tools\adb.exe"
if(!(Test-Path $adb)){$adb=(Get-Command adb -ErrorAction Stop).Source}
& $adb shell pm path $Package
if($LASTEXITCODE -ne 0){throw "Install the APK first; use -Package with actual applicationId"}
$remote="/sdcard/Android/data/$Package/files/models"
& $adb shell mkdir -p $remote
if($LASTEXITCODE -ne 0){throw "Cannot create model folder; open the app first"}
foreach($m in $models){
 & $adb push (Join-Path $root $m.Name) "$remote/$($m.Name)"
 if($LASTEXITCODE -ne 0){throw "ADB copy failed: $($m.Name)"}
}
Write-Host "Offline models copied. No Internet or API key needed for offline analysis."
