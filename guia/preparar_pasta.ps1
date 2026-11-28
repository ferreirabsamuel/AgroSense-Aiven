# preparar_pasta.ps1 - passo 2 do guia completo do agrosense
# prepara a pasta do projeto, nesta ordem:
#   1. cria as pastas sql, guia e backups dentro da pasta do projeto (C:\agrosense)
#   2. recebe os arquivos: no guia, clique em "Copiar" no bloco de cada arquivo; este script percebe a copia,
#      acerta o fim de linha, confere o sha256 com o esperado e so entao grava o arquivo
#   3. cria a .venv (o python do projeto) e instala as bibliotecas do requirements.txt
# pode rodar de novo quantas vezes quiser: arquivo que ja esta certo nao e pedido de novo,
# e arquivo diferente do esperado nunca e apagado nem sobrescrito (o script so avisa)
# uso, no powershell:  C:\agrosense\guia\preparar_pasta.ps1      (para parar antes do fim: ctrl+c)

$pasta = Split-Path -Parent $PSScriptRoot   # a pasta acima de guia, ex.: C:\agrosense
$versao_python = "3.14"                      # a versao testada com o requirements.txt

# arquivo, sha256 esperado e fim de linha (lf = so \n, como no pacote do projeto; crlf = \r\n, os .bat e .ps1)
$arquivos = @(
    @("requirements.txt", "032A96FB1C2D593B9484E2F592A43B179F767280241E58B6FA74E3567CDBA4A1", "lf"),
    @(".gitignore", "E5DED81CEC560AFA152987F376ACA8972D4C10AC51BBF8CABEA50F94B483B161", "lf"),
    @("README.md", "AF9497D8A267382D6FDEE96C8436AF369E13CCC2C2F9D579EFEE7DF3A72FC5F5", "lf"),
    @("sql\tabelas.sql", "D31CB98DA39041C256EB564D4D49E091B756509077E8B821B63F106D4E9BD7D1", "lf"),
    @("sql\views_dados.sql", "F81DF50A5940B09380847C6572F43BADAD1A288EE9FC0C974B37A00D87332E72", "lf"),
    @("sql\procedure_rega.sql", "22FF04FAB467C3223A658A12DF6C766F15D36E5BF342ACB64C1128DEA0F5561B", "lf"),
    @("sql\schema.sql", "0C051DC49E0C4B720D8596700A980CEDC00F5430BFB4F6EC70BAB2485B94799B", "lf"),
    @("sql\perfis_acesso.sql", "54363D85AA8C29896FE4FEC1BD51E53D2DEF77033344F16A5496737FA64A1DEA", "lf"),
    @("sql\teste_regra.sql", "6EB12F5046DB940535374D64BD7DCD998793606873D2EC154C87E9E81E5981B8", "lf"),
    @("sql\preparo_teste.sql", "A0942928FE874C8C411D9581764FCE8EEE5885BF927D8D20AC8B59BD2449803F", "lf"),
    @("sql\testar_perfis.sql", "432538B00B1E362EBF47B4C2680C27174B73131661709264248AD1295D19C67D", "lf"),
    @("sql\conferir_banco.sql", "C9BA60039A0CE44D9FAE0652DAA9A1872ADAB22217CA3EE3675DFE435AD753DB", "lf"),
    @("sql\alinhar_constraints.sql", "32E32148D49D8FF149F2D7CFF58905B88D061B8F058E533A4E26FC94F7EAD43E", "lf"),
    @("carregar_clima.py", "4872489AB1B73F318E7F26C28AE6E17437DB52F905D531BE1C6FB75BF7DBCAE7", "lf"),
    @("carregar_pragas.py", "825209C271C53FC139DF645508FB14D443562B9283ED0E5E23305BA30E308E5E", "lf"),
    @("caracteristicas.py", "859C5DD30928B3F04706DD0EB05183FB53438D844253A31DFD1BBF3EB4BC3824", "lf"),
    @("modelo_gorgulho.py", "7558483EAEBABCB74D96CA204350E50603A7A2ABD79A8A6E795DC4BB865E70F2", "lf"),
    @("sincronizar_clima.py", "80C2E7326CE056AF6B83B15347556F22F9B50C651427A181A6C128FE1795B254", "lf"),
    @("gerar_painel.py", "76263651AC6E4215F52C90A326213297323B5E087B1C3E2E4318910405976774", "lf"),
    @("painel_modelo.html", "42796680CF947C3F803F4CFBE154070545B55200C7CEC60E3E2F42E2260C9618", "lf"),
    @("servidor_painel.py", "C5B133CE84AC594A01095655BC1391C71803162D66809F66C95D61DCD8953AD7", "lf"),
    @("registrar_praga.py", "D1BD3A8ADD4A37F876C3BCD64235FF67F060860663A2445F38965B954997CAE4", "lf"),
    @("auth.py", "3318A98DAE7471D807B1288AC16E3E2670878AEB806A2570C79DBEE7B5713259", "lf"),
    @("criar_usuarios_mysql.py", "63D4CF86A98B03FDF95400EA491DF220C6E5054C476255674A7636E9A6D1F3FC", "lf"),
    @("rodar_coleta.bat", "702504FC7973FCC49A0C6D1EA7CB5FB17F99CB9B6CC33BB487A3A17187DDCB88", "crlf"),
    @("rodar_retreino.bat", "5A0995FD35E073CB9DAD85B209007AB34699F575AD898A06DAA9755B0140C589", "crlf"),
    @("observacao_praga_SIMULADO.csv", "F704E8775E205B46E487E77F0C4A8D59DD544C5811E0C81EACEA1450E58B5FD7", "lf"),
    @("guia\conferir_banco.sql", "C4E7ED91A234219273879B27B6AA4291F15F5F01B2EA12C375FF10887F4515CF", "lf"),
    @("guia\rodar_backup.ps1", "5A550468907B7A85FA3195B850892B076FD565068D4E9A75BC765F3C90E5E072", "crlf"),
    @("guia\conferir_instalacao.ps1", "181A069FEC0EE04FD95700B8C4536B12E1A2487D4A31C70A33B41D39FA6568D8", "crlf")
)

function Sha256([byte[]]$bytes) {
    $sha = [Security.Cryptography.SHA256]::Create()
    return (($sha.ComputeHash($bytes) | ForEach-Object { $_.ToString("X2") }) -join "")
}

function Bytes([string]$texto, [string]$fim) {
    # o navegador e o bloco de notas usam \r\n no windows: volta para o fim de linha do pacote
    $texto = $texto.Replace("`r`n", "`n")
    if ($fim -eq "crlf") { $texto = $texto.Replace("`n", "`r`n") }
    return [Text.UTF8Encoding]::new($false).GetBytes($texto)   # utf-8 sem bom, como no pacote
}

function Versoes([string]$texto, [string]$fim) {
    # o texto como veio, sem as quebras do fim e com uma quebra no fim (alguns editores tiram ou poem a ultima)
    $sem_fim = $texto.TrimEnd("`r", "`n")
    return @((Bytes $texto $fim), (Bytes $sem_fim $fim), (Bytes ($sem_fim + "`n") $fim))
}

function Situacao($item) {
    $caminho = Join-Path $pasta $item[0]
    if (-not (Test-Path $caminho)) { return "falta" }
    $bytes = [IO.File]::ReadAllBytes($caminho)
    if ((Sha256 $bytes) -eq $item[1]) { return "ok" }
    # colado no bloco de notas: mesmo texto, outro fim de linha; acerta e confere de novo
    $texto = [Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]0xFEFF)
    foreach ($b in (Versoes $texto $item[2])) {
        if ((Sha256 $b) -eq $item[1]) { [IO.File]::WriteAllBytes($caminho, $b); return "ajustado" }
    }
    # opcao b do passo 1: so a senha da linha de conexao mudou (o arquivo fica como esta)
    if ($item[0] -like "*.py") {
        $com_root = $texto -replace 'password="[^"]*"', 'password="root"'
        foreach ($b in (Versoes $com_root $item[2])) { if ((Sha256 $b) -eq $item[1]) { return "senha" } }
    }
    return "diferente"
}

function Ler-Copia {
    try { return Get-Clipboard -Raw } catch { return $null }   # a area de transferencia pode estar ocupada
}

Write-Host "Pasta do projeto: $pasta"
foreach ($sub in "sql", "guia", "backups") {
    New-Item -ItemType Directory -Force -Path (Join-Path $pasta $sub) | Out-Null
}

# 1) o que ja existe
$faltam = New-Object System.Collections.ArrayList
foreach ($item in $arquivos) {
    switch (Situacao $item) {
        "ok"        { Write-Host "OK        $($item[0])" }
        "ajustado"  { Write-Host "OK        $($item[0]) (fim de linha acertado)" }
        "senha"     { Write-Host "OK        $($item[0]) (so a senha da conexao foi trocada: opcao B do passo 1)" }
        "diferente" { Write-Host "DIFERENTE $($item[0]): nao mexi; apague ou renomeie o arquivo e rode de novo para receber pelo guia" -ForegroundColor Yellow }
        "falta"     { [void]$faltam.Add($item) }
    }
}

# 2) os que faltam chegam pela area de transferencia (botao Copiar do guia)
if ($faltam.Count -gt 0) {
    Write-Host ""
    Write-Host "Faltam $($faltam.Count) arquivo(s). No guia, clique em Copiar no bloco de cada um, em qualquer ordem."
    Write-Host "Este script percebe a copia sozinho e grava o arquivo. Para parar: ctrl+c (rodar de novo continua daqui)."
    Write-Host "Proximo: $($faltam[0][0])"
    $anterior = Ler-Copia
    $primeira = $true   # o que ja estava copiado antes de rodar o script so conta se for um arquivo do guia
    while ($faltam.Count -gt 0) {
        $texto = Ler-Copia
        if ($texto -and ($primeira -or $texto -cne $anterior)) {
            $achou = $null
            foreach ($item in $faltam) {
                foreach ($b in (Versoes $texto $item[2])) {
                    if ((Sha256 $b) -eq $item[1]) { $achou = $item; $bytes = $b; break }
                }
                if ($achou) { break }
            }
            if ($achou) {
                [IO.File]::WriteAllBytes((Join-Path $pasta $achou[0]), $bytes)
                [void]$faltam.Remove($achou)
                Write-Host "OK        $($achou[0]) gravado (sha256 $($achou[1]))" -ForegroundColor Green
                if ($faltam.Count -gt 0) { Write-Host "Proximo: $($faltam[0][0])   (faltam $($faltam.Count))" }
            } elseif (-not $primeira) {
                $n = ($texto -split "`n").Count
                Write-Host "O texto copiado ($n linhas) nao e nenhum dos arquivos que faltam: use o botao Copiar do bloco do arquivo." -ForegroundColor Yellow
            }
            $anterior = $texto
        }
        $primeira = $false
        Start-Sleep -Milliseconds 500
    }
    Write-Host "Todos os arquivos recebidos."
}

# 3) python do projeto: .venv + bibliotecas do requirements.txt
if ((Situacao $arquivos[0]) -ne "ok") {
    Write-Host "O requirements.txt ainda nao esta certo: a .venv fica para depois." -ForegroundColor Yellow
    exit 1
}
$python = Join-Path $pasta ".venv\Scripts\python.exe"
if (-not (Test-Path $python)) {
    Write-Host ""
    Write-Host "Criando a .venv com o Python $versao_python ..."
    & py "-$versao_python" -m venv (Join-Path $pasta ".venv")
    if ($LASTEXITCODE -ne 0) {
        Write-Host "FALHA: nao consegui criar a .venv. Confira o Python $versao_python (passo 1: py --list)." -ForegroundColor Red
        exit 1
    }
}
Write-Host ""
Write-Host "Instalando as bibliotecas do requirements.txt (alguns minutos na primeira vez) ..."
& $python -m pip install --disable-pip-version-check -r (Join-Path $pasta "requirements.txt")
if ($LASTEXITCODE -ne 0) {
    Write-Host "FALHA: o pip nao terminou. Confira a internet e rode este script de novo." -ForegroundColor Red
    exit 1
}
# importa cada biblioteca (prova que abre) e mostra a versao instalada de cada pacote
& $python -c "import sys, pymysql, pandas, numpy, sklearn, joblib, bcrypt, mysql.connector; from importlib.metadata import version; print('python', sys.version.split()[0], *['| ' + p + ' ' + version(p) for p in ('PyMySQL', 'pandas', 'numpy', 'scikit-learn', 'joblib', 'bcrypt', 'mysql-connector-python')])"
Write-Host ""
Write-Host "Pronto: arquivos conferidos e .venv instalada. Siga para o passo 3 do guia." -ForegroundColor Green
