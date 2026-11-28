# rodar_backup.ps1 - backup diario do agrosensea3 (guia completo, passos 14 e 15)
# grava backups\backup_AAAA-MM-DD_HHMM.sql com o mysqldump (tabelas, dados, views e a procedure)
# e, so depois de um backup que deu certo, apaga os automaticos com mais de 14 dias
# (cada arquivo tem o banco inteiro: guardar todos encheria o disco). backup feito a mao, com outro nome, fica
# a senha do root nao fica aqui: o mysqldump usa o login-path "agrosense", criado uma vez (passo 15) com
#   mysql_config_editor set --login-path=agrosense --host=localhost --user=root --password
# cada rodada escreve uma linha em backups\backup.log
# uso: C:\agrosense\guia\rodar_backup.ps1   (o agendador do windows roda sozinho, todo dia)

$pasta = Split-Path -Parent $PSScriptRoot   # a pasta acima de guia, ex.: C:\agrosense
$destino = Join-Path $pasta "backups"
$log = Join-Path $destino "backup.log"
$dias_guardados = 14
New-Item -ItemType Directory -Force -Path $destino | Out-Null

# o agendador nem sempre enxerga o path do usuario: tenta primeiro a pasta padrao do instalador do mysql 8.0
$mysqldump = "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysqldump.exe"
if (-not (Test-Path $mysqldump)) {
    $achado = Get-Command mysqldump.exe -ErrorAction SilentlyContinue
    $mysqldump = if ($achado) { $achado.Source } else { $null }
}
$quando = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
if (-not $mysqldump) {
    Add-Content -Path $log -Value "$quando | FALHA | mysqldump.exe nao encontrado (veja o passo 1 do guia)"
    Write-Host "FALHA: mysqldump.exe nao encontrado"
    exit 1
}

$arquivo = Join-Path $destino ("backup_" + (Get-Date -Format "yyyy-MM-dd_HHmm") + ".sql")
# --result-file grava o arquivo em utf-8 (o ">" do powershell 5.1 gravaria em utf-16, que o mysql nao le)
& $mysqldump --login-path=agrosense --routines --single-transaction --default-character-set=utf8mb4 "--result-file=$arquivo" agrosensea3
$codigo = $LASTEXITCODE

if ($codigo -eq 0 -and (Test-Path $arquivo) -and (Get-Item $arquivo).Length -gt 0) {
    $mb = "{0:N1}" -f ((Get-Item $arquivo).Length / 1MB)
    Add-Content -Path $log -Value "$quando | OK | $arquivo ($mb MB)"
    $limite = (Get-Date).AddDays(-$dias_guardados)
    Get-ChildItem -Path $destino -Filter "backup_????-??-??_????.sql" | Where-Object { $_.LastWriteTime -lt $limite } | ForEach-Object {
        Remove-Item -Path $_.FullName
        Add-Content -Path $log -Value "$quando | apagado (mais de $dias_guardados dias) | $($_.Name)"
    }
    Write-Host "backup OK: $arquivo ($mb MB)"
    exit 0
}
# backup pela metade nao serve para restaurar: sai da pasta para nao ser confundido com um bom
if (Test-Path $arquivo) { Remove-Item -Path $arquivo }
Add-Content -Path $log -Value "$quando | FALHA | o mysqldump terminou com o codigo $codigo"
Write-Host "FALHA no backup (codigo $codigo): veja $log"
exit 1
