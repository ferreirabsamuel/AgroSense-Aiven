@echo off
rem coleta a cada 6 h (sincronizar_clima.py): clima do dia, chuva e evaporacao de hora em hora, umidade dos
rem 2 sensores, previsao de chuva, avaliacao da rega (procedure avaliar_rega) e o painel.html refeito
rem agendar uma vez, no prompt de comando (troque c:\agrosense pela pasta do projeto, se for outra):
rem   schtasks /create /tn "AgroSense coleta" /tr "C:\agrosense\rodar_coleta.bat" /sc hourly /mo 6 /st 03:10
rem a saida de cada rodada vai para o sincronizacao.log, na mesma pasta; a ultima linha deve ser "rodada completa"
cd /d "%~dp0"
set PYTHONUTF8=1
".venv\Scripts\python.exe" sincronizar_clima.py >> sincronizacao.log 2>&1
rem codigo de saida diferente de 0 avisa o agendador do windows que a rodada teve falha
exit /b %errorlevel%
