# Load .env into current PowerShell session
$envPath = Join-Path (Get-Location) ".env"
if (-Not (Test-Path $envPath)) { Write-Error ".env not found at $envPath"; exit 1 }

Get-Content $envPath | ForEach-Object {
  if ($_ -match '^\s*#') { return }       
  if ($_ -match '^\s*$') { return }          
  $name,$value = $_ -split '=',2
  $name  = $name.Trim()
  $value = $value.Trim()
  # remove optional surrounding quotes
  if ($value.StartsWith('"') -and $value.EndsWith('"')) { $value = $value.Substring(1,$value.Length-2) }
  if ($value.StartsWith("'") -and $value.EndsWith("'")) { $value = $value.Substring(1,$value.Length-2) }
  [Environment]::SetEnvironmentVariable($name, $value, "Process")
}
Write-Host "✅ .env loaded into current session."
