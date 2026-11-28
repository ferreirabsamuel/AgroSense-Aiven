@echo off
rem retreino semanal do modelo de risco do gorgulho-da-alfafa (modelo_gorgulho.py --retreinar)
rem o modelo em uso so e trocado se o novo ganhar do palpite da semana no teste (2023 em diante);
rem quando troca, o painel e refeito e mostra a data do treino novo
rem agendar uma vez, no prompt de comando (troque c:\agrosense pela pasta do projeto, se for outra):
rem   schtasks /create /tn "AgroSense retreino" /tr "C:\agrosense\rodar_retreino.bat" /sc weekly /d SUN /st 04:00
rem a saida de cada rodada vai para o retreino.log, na mesma pasta
cd /d "%~dp0"
set PYTHONUTF8=1
echo ===== %date% %time% >> retreino.log
".venv\Scripts\python.exe" modelo_gorgulho.py --retreinar >> retreino.log 2>&1
