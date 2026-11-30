# AgroSense

## Modelo lógico

O modelo lógico das tabelas e relacionamentos está em [`docs/modelo_logico.md`](docs/modelo_logico.md).

Recomenda quando regar a partir da umidade do solo, da chuva medida e da previsão de chuva, e estima o risco de
praga (gorgulho-da-alfafa). Os dados vêm de duas APIs gratuitas, sem cadastro: a **CoAgMET** (estação HYD01, em
Hayden, Colorado, com solo e clima) e a **Open-Meteo** (previsão de chuva e de clima em 31 cenários). Tudo fica num
banco MySQL, e o resultado aparece num painel que abre no navegador. O acesso tem login com 3 perfis (passo 9).

## O que você precisa

- Windows, com internet.
- **MySQL Server 8 e MySQL Workbench**, com o usuário `root` e uma conta local com credenciais definidas no MySQL.
- **Python 3.12 ou mais novo** ([python.org](https://www.python.org/downloads/)). Na instalação, marque
  "Add python.exe to PATH".

## Passo 1. Copiar a pasta

Copie a pasta do projeto para `C:\agrosense`. Um caminho curto e sem espaços evita erro no agendamento (passo 6).
Se usar outra pasta, troque `C:\agrosense` pelo seu caminho nos comandos abaixo.

## Passo 2. Criar o banco no Workbench

1. Abra o Workbench e entre na conexão local (usuário `root`, com senha definida para a instalação local).
2. Numa aba de consulta, rode:
   ```sql
   create database agrosensea3;
   ```
3. No painel **Schemas**, à esquerda, clique em atualizar e dê **duplo clique em `agrosensea3`**. Ele fica em
   negrito: é o banco onde os próximos arquivos vão criar tudo.
4. Abra cada arquivo da pasta `sql` em **File > Open SQL Script** e execute com o raio (⚡), **nesta ordem**:
   1. `sql/tabelas.sql`: cria as 12 tabelas operacionais.
   2. `sql/auditoria_observacao_praga.sql`: cria a tabela de auditoria e uma trigger para registrar correções
      nas observações de pragas quando quantidade ou nota forem alteradas.
   3. `sql/views_dados.sql`: cria as 2 views e cadastra a estação HYD01, os 2 sensores, as pragas, os 5 estados
      do solo (cheio, úmido, adequado, seco, muito seco) e os parâmetros da regra de rega.
   4. `sql/procedure_rega.sql`: cria a procedure `avaliar_rega`, que decide se rega e grava o motivo.
   5. `sql/schema.sql`: cria a tabela `usuarios` do login (a 14ª tabela).
   6. `sql/perfis_acesso.sql`: cria os 3 perfis de acesso do MySQL (os usuários de cada perfil vêm no passo 9).
   - Banco criado com a versão antiga das tabelas? Faça backup e rode só os comandos que faltam de
     `sql/alinhar_constraints.sql` (as instruções estão no topo do arquivo).
   - Banco já em uso, de antes de 09/11/2026? Veja "Atualizar um banco que já existe", mais abaixo.
5. Confira:
   ```sql
   show full tables;
   ```
   Devem aparecer 14 linhas `BASE TABLE` e 2 linhas `VIEW`.

## Passo 3. Preparar o Python

Abra o **Prompt de Comando** (tecla Windows, digite `cmd`) e rode:

```
cd C:\agrosense
py -m venv .venv
.venv\Scripts\pip install -r requirements.txt
```

Isso cria a pasta `.venv` com o Python do projeto e as bibliotecas que ele usa. Leva alguns minutos. As versões
ficam fixas no `requirements.txt` porque foram testadas juntas; o scikit-learn precisa ser o 1.9.1, a versão com
que o `modelo_gorgulho.joblib` foi salvo.

## Passo 4. Carregar o histórico (só uma vez)

Ainda no Prompt de Comando, dentro de `C:\agrosense`:

```
.venv\Scripts\python carregar_clima.py
.venv\Scripts\python carregar_pragas.py
.venv\Scripts\python modelo_gorgulho.py
```

| Script | O que faz | O que deve aparecer |
|---|---|---|
| `carregar_clima.py` | grava o clima diário de 2012 a 29/10/2026 (`hyd01_clima.csv`) | 5416 linhas enviadas |
| `carregar_pragas.py` | grava as visitas de campo simuladas do gorgulho-da-alfafa (`observacao_praga_SIMULADO.csv`) | 405 visitas enviadas |
| `modelo_gorgulho.py` | treina o modelo de risco de pragas (só com as visitas simuladas) e salva em `modelo_gorgulho.joblib` | nota 0,977 do modelo contra 0,955 do palpite da semana, "passa no teste: True" e "modelo salvo em modelo_gorgulho.joblib" |

## Passo 5. Primeira coleta

Dê duplo clique em **`rodar_coleta.bat`**. Ele faz, em ordem:

1. busca na CoAgMET o clima do dia, a chuva e a evaporação de hora em hora e a umidade dos 2 sensores;
2. busca na Open-Meteo a chuva prevista hora a hora para as próximas 72 h, em 31 cenários (31 cenários x 72 h =
   2232 linhas por busca);
3. chama a procedure `avaliar_rega`, que grava a recomendação na tabela `avaliacao`;
4. refaz o `painel.html` com os dados novos.

O resultado de cada rodada fica no arquivo **`sincronizacao.log`**, na mesma pasta, uma linha por fonte, com
data e hora (UTC). A última linha deve ser "rodada completa"; se uma fonte falhar, as outras seguem e a última
linha diz qual falhou. Na primeira coleta, o script busca as leituras horárias dos últimos 7 dias; depois, sempre
as últimas 48 horas (rodar duas vezes não duplica nada). Se a última umidade dos 2 sensores tiver mais de 8 horas,
a rodada anota "dado desatualizado" e não grava avaliação nova.

## Passo 6. Agendar a coleta a cada 6 horas

No Prompt de Comando, rode uma vez:

```
schtasks /create /tn "AgroSense coleta" /tr "C:\agrosense\rodar_coleta.bat" /sc hourly /mo 6 /st 03:10
```

- A coleta roda às **03:10, 09:10, 15:10 e 21:10** no horário de Brasília (06:10, 12:10, 18:10 e 00:10 UTC). Se
  o computador estiver em outro fuso, ajuste o `03:10`.
- São 4 buscas de previsão por dia, uma por coleta. A coleta a cada 6 h acompanha o ciclo do GEFS, o modelo da
  previsão, que roda a cada 6 h: cada coleta pega a rodada mais nova que a Open-Meteo publicou.
- O computador precisa estar **ligado e com o seu usuário conectado**. O MySQL liga sozinho com o Windows, e o
  Workbench pode ficar fechado.
- Se uma rodada for perdida, a seguinte recupera as leituras de solo e clima. Só a previsão daquele horário se perde.
- A cada rodada, uma janela preta pisca rapidamente na tela. É normal.
- Para testar na hora, sem esperar o horário: `schtasks /run /tn "AgroSense coleta"`. Depois de 1 minuto, o fim
  do `sincronizacao.log` deve mostrar uma rodada nova.
- Para conferir: `schtasks /query /tn "AgroSense coleta"`. Para remover: `schtasks /delete /tn "AgroSense coleta" /f`.

**Retreino semanal do modelo de pragas (opcional).** Rode uma vez:

```
schtasks /create /tn "AgroSense retreino" /tr "C:\agrosense\rodar_retreino.bat" /sc weekly /d SUN /st 04:00
```

Todo domingo, o `rodar_retreino.bat` roda `modelo_gorgulho.py --retreinar`. O modelo em uso só é trocado se o
novo ganhar do palpite da semana no teste (anos de 2023 em diante); o painel mostra a data do último treino. A
saída vai para o `retreino.log`.

## Passo 7. Usar o painel

**Só para ver os dados:** dê duplo clique em `painel.html`. Depois de cada coleta, aperte F5 no navegador.

- **Irrigação:** a recomendação (Regar, Aguardar ou Não regar), a umidade do solo, a chuva prevista, o prazo até
  o gatilho (ou até o nível crítico) e o "Por que esta decisão", passo a passo. Prazo acima de 7 dias aparece como
  "mais de 7 dias", no painel e no motivo. Com "Não regar", a previsão não entra na decisão, e o painel não mostra
  quantos cenários trazem chuva.
- **Pragas:** o risco de achar a praga hoje (baixo abaixo de 20%, médio de 20% a 50%, alto a partir de 50%), os
  graus-dia do ano e as visitas registradas. "Fora do domínio" quer dizer que o clima de hoje está fora das
  faixas que o modelo viu no treino (por exemplo, fora da época das visitas).
- **Pragas > Previsão:** o risco de cada um dos próximos 7 dias, com o mesmo modelo e o clima previsto pela
  Open-Meteo (31 cenários): o número grande é a mediana e, embaixo, o menor e o maior. Se algum dia muda de
  faixa, aparece o aviso ("daqui a N dias passa para médio"). Sem internet, aparece "previsão indisponível" e o
  resto do painel sai normalmente. Essa previsão não é gravada no banco e não acende alerta.
- **Avisos no topo da página e no sino:**
  - vermelho para regar ou para risco de praga alto (a partir de 50%);
  - amarelo para "aguardar a chuva";
  - amarelo "Dados desatualizados" quando a coleta não roda há mais de 8 horas.

**Para registrar a praga encontrada numa visita de campo:**

```
cd C:\agrosense
.venv\Scripts\python servidor_painel.py
```

Abra **http://localhost:8000** no navegador, vá em **Pragas > Registrar praga**, preencha a data, escolha a fase
(ovo, larva, pupa ou adulto; o padrão é larva), preencha a **quantidade na amostra** (0 = visitei e não encontrei
praga) e clique em Registrar. Para parar o servidor, aperte Ctrl+C no Prompt de Comando. A visita fica gravada
com origem "campo". Fases diferentes no mesmo dia ficam em linhas separadas; registrar de novo o mesmo dia e a
mesma fase atualiza a contagem e a nota ("visita atualizada"). O modelo de risco continua usando só a fase larva
dos dados simulados. O servidor só atende este computador e só entrega o `painel.html`.

## Passo 8. Consultar no Workbench

```sql
-- ultimas recomendacoes de rega, com o motivo
select avaliado_em, recomendacao, deplecao_mm, gatilho_mm, cenarios_cobrem, cenarios_total, motivo
from avaliacao
order by avaliado_em desc
limit 10;

-- umidade mais recente do perfil (media dos 2 sensores)
select * from umidade_atual;

-- visitas de campo registradas pelo painel
select observado_em, quantidade, nota from observacao_praga where origem = 'campo';

-- usuarios do login (a senha nunca fica gravada, so o hash)
select id, nome, email, perfil, ativo, criado_em, ultimo_login from usuarios;
```

Todos os horários do banco estão em **UTC** (3 horas a mais que Brasília).

## Passo 9. Perfis de acesso e login

**Perfis do MySQL.** O `sql/perfis_acesso.sql` (passo 2) cria 3 papéis no MySQL, cada um com o seu usuário:

| Usuário do MySQL | Papel | O que pode |
|---|---|---|
| `agrosense_adm` | `agrosense_admin` | tudo no banco `agrosensea3`; é o usuário do `auth.py` |
| `agrosense_col` | `agrosense_coleta` | lê tudo (menos `usuarios`), grava e corrige clima, solo, previsão e visitas, e roda a `avaliar_rega`; não apaga nada |
| `agrosense_ler` | `agrosense_leitura` | só lê as 12 tabelas operacionais e as 2 views; não vê `usuarios` nem a tabela de auditoria |

Os scripts de coleta, painel e modelo continuam com o usuário `root`. Para criar os 3 usuários, no Prompt de
Comando:

```
cd C:\agrosense
.venv\Scripts\python criar_usuarios_mysql.py
```

Ele pede a senha do `root` e uma senha nova para cada usuário (duas vezes). Nada do que você digita aparece na
tela, e nenhuma senha fica gravada em arquivo. Rodar de novo troca as senhas. Para conferir, como `root`:
`show grants for agrosense_col@localhost using agrosense_coleta;`.

**Login (só no terminal).** O `auth.py` cadastra e confere usuários na tabela `usuarios`. A senha nunca é gravada, só o
hash do bcrypt. Há 3 perfis de login:

| Perfil | O que pode |
|---|---|
| `administrador` | tudo, e gerencia os usuários |
| `tecnico` | vê o painel e registra visitas |
| `consulta` | só vê o painel (é o padrão: quem é cadastrado sem perfil fica com o de menos permissão) |

O `auth.py` não tem usuário nem senha do MySQL escritos no código: ele entra com o `agrosense_adm`, e as variáveis
`DB_USER` e `DB_PASSWORD` são obrigatórias (sem elas, o `auth.py` para com "Defina a variável de ambiente ...").
Para criar o primeiro administrador, abra o **PowerShell** (tecla Windows, digite `powershell`) e rode uma linha
por vez:

```
cd C:\agrosense
$env:DB_USER = "agrosense_adm"
$env:DB_PASSWORD = [Net.NetworkCredential]::new("", (Read-Host "Senha do agrosense_adm" -AsSecureString)).Password
.venv\Scripts\python auth.py
```

A terceira linha pede a senha do `agrosense_adm` e mostra só asteriscos: a senha não aparece na tela e não fica
gravada em arquivo (não use `set DB_PASSWORD=...` no Prompt de Comando: a senha ficaria escrita na tela). As
variáveis só valem naquela janela. Escolha **2** (Cadastrar), preencha e-mail, nome, senha (8 caracteres ou mais,
até 72 bytes) e o perfil **administrador**. Depois escolha **1** para conferir o login ("Bem-vindo, ... (perfil
administrador)") e **0** para sair. O banco padrão é o `agrosensea3` (para outro: `$env:DB_NAME = "..."`). O
login funciona só no terminal: ele não está ligado ao painel nem ao `servidor_painel.py`.

## Atualizar um banco que já existe (versão final, 12/11/2026)

Para um `agrosensea3` que já está em uso. Rode no **Prompt de Comando** (cmd), não no PowerShell: no PowerShell,
o `>` grava o backup num formato que o MySQL não lê. Se o `mysql` não for reconhecido, use o caminho completo, por
exemplo `"C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe"` (o `mysqldump.exe` fica na mesma pasta). Rode
um comando por vez e confira a saída antes do próximo. Antes, copie os arquivos novos por cima da pasta
`C:\agrosense` (a pasta `.venv` continua).

1. **Backup** do banco inteiro, com a procedure (para voltar, veja "Restaurar o backup" no fim desta seção):
   ```
   cd C:\agrosense
   mysqldump -u root -p --routines agrosensea3 > backup_antes_final.sql
   ```
2. **Conferir** o que falta (este arquivo só lê, não muda nada):
   ```
   mysql -u root -p -t --default-character-set=utf8mb4 agrosensea3 < sql\conferir_banco.sql
   ```
   | Item da saída | Certo | Se não estiver |
   |---|---|---|
   | 1. `estado_solo` | id 3 = `adequado` | `update estado_solo set nome = 'adequado' where id_estado_solo = 3;` |
   | 2. `previsao_dados` | `ck_previsao_dados_cenario` com `cenario >= 0` | as linhas da `previsao_dados` no `sql/alinhar_constraints.sql` |
   | 3. `avaliacao` | `fk_avaliacao_previsao` termina com `ON DELETE SET NULL` | as 2 linhas comentadas no fim do `sql/alinhar_constraints.sql` |
   | 4. procedure | `1`, `1` e `utf8mb4` | `mysql -u root -p --default-character-set=utf8mb4 agrosensea3 < sql\procedure_rega.sql` |
   | 5. constraints que faltam | `nenhuma` | só as linhas do `sql/alinhar_constraints.sql` com os nomes listados |
   | 6. tabelas | 14 `BASE TABLE` e 2 `VIEW` (12 antes dos scripts de auditoria e login) | itens 3 e 4 abaixo |
   | 8. `parametro_solo` | uma linha: 0.300, 0.120, 610, 0.50, 0.75, 5.00, 0.75 e 0.60 | não insira outra linha; anote a saída e combine antes de mudar |
   | 9. `sensor`, `estado_solo`, `estacao` | 2 sensores (4 e 24), 5 estados e 1 estação (HYD01, 40.499, -107.181, -07:00) | não rode o `views_dados.sql` de novo: ele insere estas linhas |
   | 10. temperatura do solo | em outubro, de 10 a 18 (celsius), e o comentário diz celsius | de 50 a 65 é fahrenheit: anote e combine antes de mudar o comentário |
   | 11. `avaliacao` | os motivos antigos continuam com o texto da época | nada: o histórico não é reescrito |

   A procedure vai sempre pelo arquivo inteiro, no Prompt de Comando: no Workbench, o Ctrl+Enter roda só um
   comando e quebra no `delimiter`. O `--default-character-set=utf8mb4` evita acento quebrado no motivo.
3. **Login e perfis** (rode o `perfis_acesso.sql` sempre depois do `procedure_rega.sql`: recriar a procedure apaga
   o direito de executar do perfil de coleta):
   ```
   mysql -u root -p --default-character-set=utf8mb4 agrosensea3 < sql\auditoria_observacao_praga.sql
   mysql -u root -p --default-character-set=utf8mb4 agrosensea3 < sql\schema.sql
   mysql -u root -p --default-character-set=utf8mb4 agrosensea3 < sql\perfis_acesso.sql
   .venv\Scripts\python criar_usuarios_mysql.py
   ```
4. **Bibliotecas:** `.venv\Scripts\pip install -r requirements.txt`
5. **Coleta:** dê duplo clique no `rodar_coleta.bat`, uma vez. Ele busca os dados de hoje, grava uma avaliação nova
   e refaz o `painel.html`. Não chame a procedure à mão: cada chamada grava uma linha na `avaliacao`. A última linha
   do `sincronizacao.log` deve ser "rodada completa".
6. **Primeiro administrador:** passo 9 (no PowerShell: `DB_USER`, `DB_PASSWORD` e `auth.py`, opção 2).
7. **Conferir de novo** com o `sql\conferir_banco.sql`: 14 tabelas, 2 views e 3 usuários com papel padrão.
8. **Testar os perfis** com cada usuário. O teste não deixa nada no banco: o que grava é desfeito, e o que apaga
   mira uma linha e uma tabela que não existem. O topo do arquivo diz o que cada perfil deve conseguir:
   ```
   mysql -u agrosense_ler -p -t -v -f agrosensea3 < sql\testar_perfis.sql
   mysql -u agrosense_col -p -t -v -f agrosensea3 < sql\testar_perfis.sql
   mysql -u agrosense_adm -p -t -v -f agrosensea3 < sql\testar_perfis.sql
   ```

**Restaurar o backup** (só se a atualização der errado). No Prompt de Comando, dentro de `C:\agrosense`:
```
mysql -u root -p agrosensea3 < backup_antes_final.sql
```
O backup inclui as tabelas, views, triggers e procedures existentes quando ele foi feito. Se restaurar um backup
anterior à criação da auditoria, execute `sql\auditoria_observacao_praga.sql` depois para recriar a tabela e a trigger.
As contas do MySQL (`agrosense_adm`, `_col`, `_ler`) não estão no backup e continuam existindo. Depois de restaurar,
rode o `sql\perfis_acesso.sql` de novo
(passo 3): recriar a procedure apaga o direito de executar do perfil de coleta.

## Testar a regra de rega (opcional)

O arquivo `sql/teste_regra.sql` monta 6 situações de solo e chuva e confere a decisão de cada uma, sem mexer no
banco real.

1. Crie outro banco: `create database agrosensea3_teste;`
2. Dê duplo clique nele, em **Schemas**.
3. Execute `sql/tabelas.sql`, `sql/views_dados.sql`, `sql/procedure_rega.sql` e `sql/teste_regra.sql`, nessa ordem.

A última tabela mostrada deve ter 6 linhas, nesta ordem de recomendação: `regar` (9 de 31 cenários), `aguardar`
(20 de 31), `nao regar` (solo adequado), `regar` (passou do nível crítico), `regar` (chuva só depois do nível
crítico) e `nao regar` (solo cheio, depleção 0,00). O banco grava sem acento; o painel mostra com acento.

Para ver o painel do banco de teste: `set AGROSENSE_BANCO=agrosensea3_teste` e depois
`.venv\Scripts\python gerar_painel.py` (no mesmo Prompt de Comando). Sem essa variável, o painel lê o `agrosensea3`.

## Limites do projeto

- **Campo estrangeiro:** os dados são de Hayden, Colorado (EUA). O "talhão" é o entorno de uma estação (HYD01), e
  a cultura não está definida: a alfafa aparece só no módulo de pragas.
- **Um único ponto de medição:** uma estação com 2 profundidades (4 e 24 polegadas); o perfil é a média simples
  dos dois sensores.
- **Valores de solo genéricos:** capacidade de campo 0,30 e ponto de murcha 0,12 m³/m³, dentro das faixas
  publicadas, mas sem calibração para este solo. O sistema não detecta encharcamento real.
- **Escolhas de projeto sem fonte:** nível crítico de 75%, corte de 60% dos cenários, janelas de 6 h (coleta) e
  72 h (previsão), cortes de 25% e 75% dos estados do solo e faixas de risco de praga de 20% e 50%.
- **Previsão de 72 h e prazos projetados:** a previsão de chuva cobre 72 h, e chuva depois disso não é vista
  (ampliar além de 72 h é trabalho futuro). A previsão perde qualidade quanto mais distante a hora; o corte de 60%
  dos cenários absorve parte dessa incerteza. O mínimo de 5 mm é aplicado à chuva acumulada desde o início da
  janela, não a cada chuva separada. A evaporação é mantida constante no prazo (o ritmo da ETo das últimas 24 h vale
  para a janela inteira), e o "cerca de X mm" do motivo é aproximado: a regra confere hora a hora, e a chuva que
  chega mais tarde precisa ser maior. Uma previsão perdida (coleta parada) não se recupera, as leituras de solo e
  clima, sim. Os prazos ("chega ao gatilho em cerca de N h") são projeção no ritmo atual da evaporação (ETo das
  últimas 24 h), que muda muito de um dia para o outro; acima de 7 dias o painel e o motivo dizem só "mais de 7
  dias", e a coluna `horas_ate_critico` guarda o número calculado. A ETo é a de referência, sem coeficiente de
  cultura.
- **Neve:** o pluviômetro mede só chuva líquida; neve não é tratada.
- **Pragas é experimental:** o modelo aprendeu com dados **simulados** de graus-dia, e o AUC só mostra que o código
  funciona, não que o modelo acerta no campo. Fora da época das visitas (abril a setembro) o clima fica fora do
  domínio do treino e a porcentagem é só indicativa. A previsão de 7 dias usa clima previsto, que erra mais quanto
  mais distante o dia; se a coleta ficou parada, os primeiros dias da tira podem sair como "dados insuficientes".
- **Computador e serviços:** o computador do usuário é o servidor: a coleta só roda com ele ligado, e o painel é
  uma página estática refeita a cada coleta. O MySQL 8.0 possivelmente está fora de suporte (não verificado). Os
  dados seguem os termos de uso e de atribuição da CoAgMET e da Open-Meteo.
- **Sem promessa de resultado:** o sistema não afirma economia de água nem acerto no campo.
- **Só o quando, não o quanto:** a regra diz se é hora de irrigar; não calcula a lâmina de água a aplicar.

## Se algo der errado

| Mensagem ou sintoma | O que fazer |
|---|---|
| `Access denied for user 'root'` | a senha do MySQL não é `root`; os scripts usam as credenciais locais configuradas |
| `Can't connect to MySQL server on 'localhost'` | o MySQL está parado: abra **Serviços** do Windows, procure **MySQL80** (ou parecido) e clique em Iniciar |
| `No module named pymysql` (ou `pandas`, `bcrypt`, `mysql`) | o comando usou outro Python: rode com `.venv\Scripts\python`, como nos exemplos. Se continuar, rode `.venv\Scripts\pip install -r requirements.txt` |
| `Defina a variável de ambiente DB_USER` (ou `DB_PASSWORD`) | rode as linhas do `$env:DB_USER` e do `$env:DB_PASSWORD` na mesma janela do PowerShell, antes do `auth.py` (passo 9) |
| `Access denied for user 'agrosense_adm'` (ou `_col`, `_ler`) | senha errada ou usuário ainda não criado: rode o `criar_usuarios_mysql.py` (passo 9) |
| `execute command denied ... avaliar_rega` | o `procedure_rega.sql` foi rodado de novo: rode o `sql\perfis_acesso.sql` depois dele |
| acento quebrado no motivo da rega ("atÃ©" em vez de "até") | a procedure foi criada sem utf8mb4: rode o `procedure_rega.sql` e depois o `perfis_acesso.sql` com `--default-character-set=utf8mb4` |
| `InconsistentVersionWarning` ou erro ao abrir o `modelo_gorgulho.joblib` | o scikit-learn não é o 1.9.1: rode `.venv\Scripts\pip install -r requirements.txt` |
| "Previsão indisponível" na aba Pragas | a Open-Meteo não respondeu (sem internet ou fora do ar); o resto do painel sai normal, e a próxima coleta tenta de novo |
| faixa amarela "Dados desatualizados" no painel | a coleta não rodou: veja o fim do `sincronizacao.log` e rode o `rodar_coleta.bat` de novo |
| o formulário de registro de praga não grava | o painel foi aberto como arquivo: use o `servidor_painel.py` e http://localhost:8000 |
