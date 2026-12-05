$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
Add-Type -Path (Join-Path $root 'Bin/DeskPagesNative.dll')
$type=[DeskPagesSnapshotSession]
$flags=[Reflection.BindingFlags]'Instance,NonPublic'
foreach($pixels in @($false,$true)){
 # Avoid the real constructor: no live hooks, user files or application state.
 $session=[Runtime.Serialization.FormatterServices]::GetUninitializedObject($type)
 $type.GetField('forceWarm',$flags).SetValue($session,$pixels)
 $session.Captured('1:fixture',$false)
 $actual=[int]$type.GetField('forcePixels',$flags).GetValue($session)
 if(($actual -ne 0) -ne $pixels){throw 'A failed verification escalated into forced pixel capture, or lost an actual pixel refresh.'}
 if([int]$type.GetField('pending',$flags).GetValue($session) -ne 1){throw 'A failed warm was not eligible for retry.'}
}
Write-Host 'PASS: failed verification preserves check-only intent; an actual pixel-change failure still requests pixels; no live constructor or desktop mutation.'
