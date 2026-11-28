# conferir_instalacao.ps1 - passo 17 do guia completo do agrosense
# confere a instalacao inteira sem mudar nada e imprime OK ou FALHA em cada item:
#   arquivos (sha256), pastas, python e bibliotecas, mysql, banco (guia\conferir_banco.sql),
#   tarefas agendadas, painel, log da coleta, modelo e backup
# uso, no powershell:  C:\agrosense\guia\conferir_instalacao.ps1

$pasta = Split-Path -Parent $PSScriptRoot   # a pasta acima de guia, ex.: C:\agrosense
$script:ok = 0
$script:falha = 0

function Item([bool]$passou, [string]$nome, [string]$detalhe) {
    if ($passou) {
        $script:ok++
        Write-Host ("OK     " + $nome + "  " + $detalhe) -ForegroundColor Green
    } else {
        $script:falha++
        Write-Host ("FALHA  " + $nome + "  " + $detalhe) -ForegroundColor Red
    }
}

function Sha256([byte[]]$bytes) {
    $sha = [Security.Cryptography.SHA256]::Create()
    return (($sha.ComputeHash($bytes) | ForEach-Object { $_.ToString("X2") }) -join "")
}

function Horas-Desde([datetime]$quando) { return ((Get-Date) - $quando).TotalHours }

# ---------------------------------------------------------------- 1. arquivos
# arquivo e sha256 esperado (os mesmos do guia); o preparar_pasta.ps1 e este arquivo so precisam existir
$arquivos = @(
    @("requirements.txt", "032A96FB1C2D593B9484E2F592A43B179F767280241E58B6FA74E3567CDBA4A1"),
    @(".gitignore", "E5DED81CEC560AFA152987F376ACA8972D4C10AC51BBF8CABEA50F94B483B161"),
    @("README.md", "AF9497D8A267382D6FDEE96C8436AF369E13CCC2C2F9D579EFEE7DF3A72FC5F5"),
    @("sql\tabelas.sql", "D31CB98DA39041C256EB564D4D49E091B756509077E8B821B63F106D4E9BD7D1"),
    @("sql\views_dados.sql", "F81DF50A5940B09380847C6572F43BADAD1A288EE9FC0C974B37A00D87332E72"),
    @("sql\procedure_rega.sql", "22FF04FAB467C3223A658A12DF6C766F15D36E5BF342ACB64C1128DEA0F5561B"),
    @("sql\schema.sql", "0C051DC49E0C4B720D8596700A980CEDC00F5430BFB4F6EC70BAB2485B94799B"),
    @("sql\perfis_acesso.sql", "54363D85AA8C29896FE4FEC1BD51E53D2DEF77033344F16A5496737FA64A1DEA"),
    @("sql\teste_regra.sql", "6EB12F5046DB940535374D64BD7DCD998793606873D2EC154C87E9E81E5981B8"),
    @("sql\preparo_teste.sql", "A0942928FE874C8C411D9581764FCE8EEE5885BF927D8D20AC8B59BD2449803F"),
    @("sql\testar_perfis.sql", "432538B00B1E362EBF47B4C2680C27174B73131661709264248AD1295D19C67D"),
    @("sql\conferir_banco.sql", "C9BA60039A0CE44D9FAE0652DAA9A1872ADAB22217CA3EE3675DFE435AD753DB"),
    @("sql\alinhar_constraints.sql", "32E32148D49D8FF149F2D7CFF58905B88D061B8F058E533A4E26FC94F7EAD43E"),
    @("carregar_clima.py", "4872489AB1B73F318E7F26C28AE6E17437DB52F905D531BE1C6FB75BF7DBCAE7"),
    @("carregar_pragas.py", "825209C271C53FC139DF645508FB14D443562B9283ED0E5E23305BA30E308E5E"),
    @("caracteristicas.py", "859C5DD30928B3F04706DD0EB05183FB53438D844253A31DFD1BBF3EB4BC3824"),
    @("modelo_gorgulho.py", "7558483EAEBABCB74D96CA204350E50603A7A2ABD79A8A6E795DC4BB865E70F2"),
    @("sincronizar_clima.py", "80C2E7326CE056AF6B83B15347556F22F9B50C651427A181A6C128FE1795B254"),
    @("gerar_painel.py", "76263651AC6E4215F52C90A326213297323B5E087B1C3E2E4318910405976774"),
    @("painel_modelo.html", "42796680CF947C3F803F4CFBE154070545B55200C7CEC60E3E2F42E2260C9618"),
    @("servidor_painel.py", "C5B133CE84AC594A01095655BC1391C71803162D66809F66C95D61DCD8953AD7"),
    @("registrar_praga.py", "D1BD3A8ADD4A37F876C3BCD64235FF67F060860663A2445F38965B954997CAE4"),
    @("auth.py", "3318A98DAE7471D807B1288AC16E3E2670878AEB806A2570C79DBEE7B5713259"),
    @("criar_usuarios_mysql.py", "63D4CF86A98B03FDF95400EA491DF220C6E5054C476255674A7636E9A6D1F3FC"),
    @("rodar_coleta.bat", "702504FC7973FCC49A0C6D1EA7CB5FB17F99CB9B6CC33BB487A3A17187DDCB88"),
    @("rodar_retreino.bat", "5A0995FD35E073CB9DAD85B209007AB34699F575AD898A06DAA9755B0140C589"),
    @("observacao_praga_SIMULADO.csv", "F704E8775E205B46E487E77F0C4A8D59DD544C5811E0C81EACEA1450E58B5FD7"),
    @("guia\conferir_banco.sql", "C4E7ED91A234219273879B27B6AA4291F15F5F01B2EA12C375FF10887F4515CF"),
    @("guia\rodar_backup.ps1", "5A550468907B7A85FA3195B850892B076FD565068D4E9A75BC765F3C90E5E072")
)
Write-Host "== arquivos ($pasta)"
foreach ($item in $arquivos) {
    $caminho = Join-Path $pasta $item[0]
    if (-not (Test-Path $caminho)) { Item $false $item[0] "nao existe: receba pelo preparar_pasta.ps1 (passo 2)"; continue }
    $bytes = [IO.File]::ReadAllBytes($caminho)
    $hash = Sha256 $bytes
    if ($hash -eq $item[1]) { Item $true $item[0] "sha256 igual ao do guia"; continue }
    # opcao b do passo 1: so a senha da linha de conexao foi trocada
    $texto = [Text.Encoding]::UTF8.GetString($bytes) -replace 'password="[^"]*"', 'password="root"'
    if ($item[0] -like "*.py" -and (Sha256 ([Text.UTF8Encoding]::new($false).GetBytes($texto))) -eq $item[1]) {
        Item $true $item[0] "igual ao do guia, so com a senha da conexao trocada (opcao B)"
    } else {
        Item $false $item[0] "sha256 diferente do guia ($hash): rode o preparar_pasta.ps1 (passo 2)"
    }
}
foreach ($nome in "guia\preparar_pasta.ps1", "guia\conferir_instalacao.ps1") {
    Item (Test-Path (Join-Path $pasta $nome)) $nome "existe (o hash dele esta no passo 2 do guia)"
}

# o csv do clima e baixado da coagmet no passo 9: confere o formato (o hash muda se a coagmet corrigir algum dia)
$csv = Join-Path $pasta "hyd01_clima.csv"
if (Test-Path $csv) {
    $linhas = [IO.File]::ReadAllLines($csv)
    $certo = $linhas[0] -eq "data,tavg,tmax,tmin,rhmax,rhmin,chuva,eto" -and $linhas[1].StartsWith("2012-01-01,")
    Item $certo "hyd01_clima.csv" ("$($linhas.Count - 1) dias de $($linhas[1].Split(',')[0]) a $($linhas[-1].Split(',')[0]); sha256 " + (Sha256 ([IO.File]::ReadAllBytes($csv))))
} else {
    Item $false "hyd01_clima.csv" "nao existe: baixe no passo 9"
}

# ---------------------------------------------------------------- 2. pastas e python
Write-Host ""
Write-Host "== pastas e python"
foreach ($sub in "sql", "guia", "backups") { Item (Test-Path (Join-Path $pasta $sub)) "pasta $sub" "" }
$python = Join-Path $pasta ".venv\Scripts\python.exe"
if (Test-Path $python) {
    $versao = (& $python -c "import sys; print(sys.version.split()[0])")
    Item ($versao -like "3.14.*") "python da .venv" "versao $versao (testado com 3.14)"
    $instalado = @{}
    foreach ($linha in (& $python -m pip freeze --disable-pip-version-check)) {
        $partes = $linha -split "=="
        if ($partes.Count -eq 2) { $instalado[$partes[0].ToLower().Replace("_", "-")] = $partes[1] }
    }
    foreach ($linha in (Get-Content (Join-Path $pasta "requirements.txt"))) {
        if ($linha -match "^([A-Za-z0-9_.-]+)==(.+)$") {
            $nome = $Matches[1].ToLower().Replace("_", "-")
            Item ($instalado[$nome] -eq $Matches[2]) "biblioteca $($Matches[1])" "instalada $($instalado[$nome]), pedida $($Matches[2])"
        }
    }
} else {
    Item $false "python da .venv" "a .venv nao existe: rode o preparar_pasta.ps1 (passo 2)"
}

# ---------------------------------------------------------------- 3. mysql
Write-Host ""
Write-Host "== mysql"
$servico = Get-Service -Name "MySQL*" -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq "Running" } | Select-Object -First 1
$porta = Get-NetTCPConnection -LocalPort 3306 -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
$detalhe = if ($servico) { "servico $($servico.Name) rodando" } elseif ($porta) { "porta 3306 aberta" } else { "servico parado e porta 3306 fechada" }
Item ([bool]($servico -or $porta)) "servidor mysql" $detalhe
$mysql = Get-Command mysql.exe -ErrorAction SilentlyContinue
if ($mysql) {
    $versao = (& mysql.exe --version) -join " "
    Item ($versao -match "Ver 8\.0\.") "mysql.exe no path" $versao
    $caminho = & mysql_config_editor.exe print --login-path=agrosense
    Item (($caminho -join " ") -match 'user = "?root"?') "login-path agrosense" "(passo 15: mysql_config_editor)"
} else {
    Item $false "mysql.exe no path" "nao achei: veja o passo 1 (PATH)"
}

# ---------------------------------------------------------------- 4. banco (guia\conferir_banco.sql, como root)
Write-Host ""
Write-Host "== banco agrosensea3 (guia\conferir_banco.sql)"
if ($mysql) {
    $sql = Get-Content -Raw (Join-Path $pasta "guia\conferir_banco.sql")
    $saida = $sql | & mysql.exe --login-path=agrosense --batch --skip-column-names agrosensea3 2>&1
    $linhas_ok = 0
    foreach ($linha in $saida) {
        $partes = "$linha" -split "`t"
        if ($partes.Count -eq 4) {
            Item ($partes[0] -eq "OK") $partes[1] ("encontrado: " + $partes[2] + " | esperado: " + $partes[3])
            $linhas_ok++
        } else {
            Write-Host "       $linha"
        }
    }
    if ($linhas_ok -eq 0) { Item $false "consulta do banco" "o mysql nao respondeu (veja a mensagem acima)" }
}

# ---------------------------------------------------------------- 5. tarefas agendadas
Write-Host ""
Write-Host "== tarefas agendadas"
foreach ($nome in "AgroSense coleta", "AgroSense retreino", "AgroSense backup") {
    $tarefa = Get-ScheduledTask -TaskName $nome -ErrorAction SilentlyContinue
    if (-not $tarefa) { Item $false $nome "nao existe: crie no passo 14"; continue }
    $info = Get-ScheduledTaskInfo -TaskName $nome
    $bateria = -not $tarefa.Settings.DisallowStartIfOnBatteries
    $resultado = if ($info.LastTaskResult -eq 267011) { "ainda nao rodou" } elseif ($info.LastTaskResult -eq 267009) { "rodando agora" } else { "ultimo resultado $($info.LastTaskResult)" }
    Item ($tarefa.State -ne "Disabled" -and $bateria -and $info.LastTaskResult -in 0, 267009, 267011) $nome ("estado $($tarefa.State), roda na bateria: $bateria, $resultado, proxima $($info.NextRunTime)")
}

# ---------------------------------------------------------------- 6. painel, log, modelo e backup
Write-Host ""
Write-Host "== painel, coleta, modelo e backup"
$painel = Join-Path $pasta "painel.html"
if (Test-Path $painel) {
    $idade = Horas-Desde (Get-Item $painel).LastWriteTime
    $preenchido = -not (Select-String -Path $painel -Pattern "__DADOS__" -SimpleMatch -Quiet)
    Item ($preenchido -and $idade -lt 8) "painel.html" ("refeito ha {0:N1} h (a coleta refaz a cada 6 h)" -f $idade)
} else {
    Item $false "painel.html" "nao existe: rode a coleta (passo 11)"
}
$log = Join-Path $pasta "sincronizacao.log"
if (Test-Path $log) {
    $ultima = Get-Content $log -Encoding UTF8 | Where-Object { $_.Trim() } | Select-Object -Last 1
    Item ($ultima -match "rodada completa") "sincronizacao.log" "ultima linha: $ultima"
} else {
    Item $false "sincronizacao.log" "nao existe: rode o rodar_coleta.bat (passo 11)"
}
Item (Test-Path (Join-Path $pasta "modelo_gorgulho.joblib")) "modelo_gorgulho.joblib" "(passo 10)"
$backup = Get-ChildItem -Path (Join-Path $pasta "backups") -Filter "backup_????-??-??_????.sql" -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime | Select-Object -Last 1
if ($backup) {
    Item ((Horas-Desde $backup.LastWriteTime) -lt 26) "backup diario" ("{0} ({1:N1} MB)" -f $backup.Name, ($backup.Length / 1MB))
} else {
    Item $false "backup diario" "nenhum backups\backup_AAAA-MM-DD_HHMM.sql: rode o guia\rodar_backup.ps1 (passo 15)"
}

Write-Host ""
$cor = if ($script:falha -eq 0) { "Green" } else { "Red" }
Write-Host "Resultado: $($script:ok) OK, $($script:falha) FALHA" -ForegroundColor $cor
