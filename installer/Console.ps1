# Backend status and diagnostics. The shared launcher handles all target selection.
function Show-Step([int]$Number, [string]$Text) {
    $bar = ('#' * ($Number * 6)).PadRight(18, '-')
    Write-Host "  [$bar]  $Number/3  $Text" -ForegroundColor Cyan
}
function Show-Recovery([string]$Message) {
    Write-Host "STOPPED  $Message" -ForegroundColor Yellow
    switch -Regex ($Message) {
        'checksum|payload|package' { Write-Host 'Extract the full Windows player ZIP into a new folder and try again.'; break }
        'watcher|mapping|mapped|session|process|confirm' { Write-Host 'Check the active VISE session and its individual plugin watcher. Keep any backups.'; break }
        'Unknown|modified|Both LoveNPC' { Write-Host 'Keep both files. Check which package owns them before trying again.'; break }
        'Cancelled' { break }
        default { Write-Host 'Check the selected launcher folder, its VISE installation and file permissions.' }
    }
}
