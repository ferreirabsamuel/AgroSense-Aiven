# Usar o AgroSense localmente com o MySQL da Aiven

Esta pasta e uma copia de trabalho. O projeto original nao foi alterado.

## 1. Preparar as credenciais locais

1. Copie `.env.example` para um arquivo chamado `.env` nesta pasta.
2. No console Aiven, abra o servico MySQL e baixe o **CA certificate**. Salve o arquivo aqui como `ca.pem`.
3. Edite `.env` e substitua `COLE_A_SENHA_DA_AIVEN_AQUI` pela senha do usuario `avnadmin`.
4. Mantenha `.env` e `ca.pem` apenas no computador; nao os envie ao GitHub nem compartilhe a senha.

O `.env.example` ja traz o host, a porta e o banco deste servico. Se esses dados mudarem, copie os valores atuais da tela **Connection information** da Aiven.

## 2. Instalar as bibliotecas

Abra um terminal nesta pasta e execute:

```powershell
py -m venv .venv
.venv\Scripts\python -m pip install -r requirements.txt
```

## 3. Gerar e abrir o painel

Com `.env` e `ca.pem` configurados, execute:

```powershell
.venv\Scripts\python gerar_painel.py
.venv\Scripts\python servidor_painel.py
```

Abra `http://localhost:8000` no navegador. Para parar o servidor, volte ao terminal e pressione **Ctrl+C**.

O painel usa o banco remoto Aiven. Os scripts de coleta e atualizacao tambem usam essa conexao; execute-os somente quando quiser gravar/atualizar dados.

## Publicar o painel no Render

O site pode ficar no Render enquanto o MySQL permanece na Aiven. Para criar um Web Service, envie esta copia para um repositorio GitHub proprio e conecte o repositorio ao Render.

- Build Command: `pip install -r requirements.txt`
- Start Command: `python gerar_painel.py && python servidor_painel.py`
- Escolha um servico Web gratuito e a regiao Virginia, se disponivel.
- Em Environment Variables, configure `DB_HOST`, `DB_PORT`, `DB_USER`, `DB_PASSWORD`, `DB_NAME` e `DB_SSL_CA_FILE=ca.pem`. Use os valores de Connection information da Aiven; adicione a senha so no painel do Render, nunca no repositorio.
- No Aiven, mantenha seu IP atual permitido e acrescente as faixas de saida do servico Render. Consulte-as em Render > servico > Connect > Outbound. Nao abra o MySQL para todos os IPs.

O servico gratuito do Render pode dormir apos 15 minutos sem acessos e levar cerca de um minuto para acordar. O filesystem do plano gratuito e temporario; por isso o comando de inicio regenera `painel.html` ao iniciar.

## Coleta agendada (GitHub Actions -> Render -> Aiven)

O workflow `.github/workflows/sincronizar.yml` chama o Render a cada seis horas (minuto 17) e tambem pode ser iniciado manualmente pela aba **Actions** do GitHub. O GitHub apenas chama o endpoint; a coleta roda no mesmo Web Service Render que acessa o Aiven. O painel continua sendo regenerado pelo script de coleta.

Antes de ativar o workflow:

1. No Render, adicione a variavel `SYNC_TOKEN` com um token aleatorio longo. Guarde o valor; nao o coloque no codigo.
2. No GitHub, abra **Settings > Secrets and variables > Actions > New repository secret** e crie `SYNC_TOKEN` com o mesmo valor.
3. Crie o secret `RENDER_SYNC_URL` com o endereco completo `https://SEU-SERVICO.onrender.com/sync`.
4. No Aiven, permita as faixas de saida do Web Service Render (Connect > Outbound). Nao adicione os IPs do GitHub nem abra o banco para todos.
5. Mantenha o repositorio privado se o codigo nao deve ser publico. Em repositorios privados, confirme que as execucoes Actions cabem na franquia do seu plano.

A primeira chamada pode apenas acordar o Web Service gratuito. O workflow espera o endpoint `/health` responder antes de iniciar a coleta e acompanha o resultado em `/sync/status`. O agendamento do GitHub pode atrasar alguns minutos; a coleta refaz uma janela recente para recuperar dados publicados com atraso.
