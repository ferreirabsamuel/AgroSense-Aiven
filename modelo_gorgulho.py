import os
import subprocess
import sys
from datetime import datetime

import joblib
import numpy as np
import pandas as pd
import pymysql
from db import conectar_pymysql
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import roc_auc_score

# treina o modelo de risco do gorgulho-da-alfafa e salva em modelo_gorgulho.joblib
# uso: python modelo_gorgulho.py               (primeiro treino)
#      python modelo_gorgulho.py --retreinar   (retreino semanal do rodar_retreino.bat: se trocar o modelo, refaz o painel)
# nos dois casos o modelo em uso so e trocado se o novo passar no teste
estacao = "HYD01"
praga = "Hypera postica"
origem = "simulado"   # so dado simulado enquanto nao houver visita de campo suficiente (nao misturar as duas)
arquivo = "modelo_gorgulho.joblib"
retreinar = "--retreinar" in sys.argv

conexao = conectar_pymysql(database="agrosensea3")
cursor = conexao.cursor()

def consulta(sql, parametros):
    cursor.execute(sql, parametros)
    return pd.DataFrame(cursor.fetchall(), columns=[c[0] for c in cursor.description])

clima = consulta(
    """select c.data, c.temp_media_c, c.temp_max_c, c.temp_min_c, c.umid_max_pct, c.umid_min_pct, c.chuva_mm, c.eto_mm
       from clima_diario c join estacao e on e.id_estacao = c.id_estacao
       where e.codigo = %s order by c.data""", (estacao,))

obs = consulta(
    """select o.observado_em, o.quantidade, o.origem
       from observacao_praga o
       join estacao e on e.id_estacao = o.id_estacao
       join praga p on p.id_praga = o.id_praga
       where e.codigo = %s and p.nome_cientifico = %s and o.estagio = 'larva' and o.origem = %s""",
    (estacao, praga, origem))
conexao.close()

clima["data"] = pd.to_datetime(clima["data"])
clima = clima.set_index("data").astype(float).asfreq("D")   # asfreq garante um dia por linha, sem buracos
obs["observado_em"] = pd.to_datetime(obs["observado_em"])
print("clima:", len(clima), "dias | visitas:", obs["origem"].value_counts().to_dict())

# graus-dia, base 48 f (= 8,89 c), mesma regra da simulacao, agora em celsius
base = (48 - 32) / 1.8
clima[["temp_max_c", "temp_min_c"]] = clima[["temp_max_c", "temp_min_c"]].interpolate(limit=5)
minima = clima["temp_min_c"].clip(lower=base)
clima["dd"] = np.where(clima["temp_max_c"] > base, (clima["temp_max_c"] + minima) / 2 - base, 0.0)
clima["dd_acum"] = clima.groupby(clima.index.year)["dd"].cumsum()
clima["umid"] = (clima["umid_max_pct"] + clima["umid_min_pct"]) / 2

# caracteristicas de um dia: so usam dias ANTERIORES a visita (shift(1): o modelo nao pode ver o futuro)
anterior = clima.shift(1)
car = pd.DataFrame(index=clima.index)
car["dd_acum"] = anterior["dd_acum"]
car["temp_7"] = anterior["temp_media_c"].rolling(7, min_periods=4).mean()
car["umid_7"] = anterior["umid"].rolling(7, min_periods=4).mean()
car["chuva_7"] = anterior["chuva_mm"].rolling(7, min_periods=4).sum()
car["eto_7"] = anterior["eto_mm"].rolling(7, min_periods=4).sum()
car["dia_ano"] = clima.index.day_of_year
caracteristicas = list(car.columns)
# unidades das caracteristicas (as do banco: clima_diario ja esta em celsius, milimetros e umidade de 0 a 100)
unidades = {"dd_acum": "graus-dia em c (base 8,89 c = 48 f), somados desde 1 de janeiro",
            "temp_7": "c, media dos 7 dias anteriores", "umid_7": "% (0 a 100), umidade do ar, media dos 7 dias anteriores",
            "chuva_7": "mm, soma dos 7 dias anteriores", "eto_7": "mm, soma dos 7 dias anteriores",
            "dia_ano": "dia do ano (1 a 366)"}

dados = obs.merge(car, left_on="observado_em", right_index=True, how="left").dropna(subset=caracteristicas)
dados["tem_larva"] = dados["quantidade"] > 0
dados["ano"] = dados["observado_em"].dt.year
X, y = dados[caracteristicas], dados["tem_larva"]
print("visitas usadas:", len(dados), "| com larva:", round(y.mean(), 2))

# teste por tempo: treina ate 2022 e testa de 2023 em diante (anos que o modelo nao viu)
treino = dados["ano"] <= 2022
rf_model = RandomForestClassifier(random_state=1, min_samples_leaf=5)
rf_model.fit(X[treino], y[treino])
rf_auc = roc_auc_score(y[~treino], rf_model.predict_proba(X[~treino])[:, 1])

# palpite simples: taxa de visitas com larva na mesma semana do ano
taxa_semana = y[treino].groupby(X.loc[treino, "dia_ano"] // 7).mean()
palpite = (X.loc[~treino, "dia_ano"] // 7).map(taxa_semana).fillna(y[treino].mean())
auc_semana = roc_auc_score(y[~treino], palpite)
passou = rf_auc > auc_semana

print("\nnota (auc) da floresta: {:.3f}".format(rf_auc))
print("nota (auc) da media da semana: {:.3f}".format(auc_semana))
print("passa no teste:", passou)

# modelo final com todas as visitas, salvo para o painel usar
final_model = RandomForestClassifier(random_state=1, min_samples_leaf=5)
final_model.fit(X, y)
if not passou and os.path.exists(arquivo):
    # a floresta nao ganhou do palpite: o modelo em uso continua (o painel mostra a data do treino dele)
    print("modelo NAO trocado: o novo nao ganhou do palpite da semana; continua o de",
          joblib.load(arquivo)["treinado_em"])
    sys.exit(1)
joblib.dump({
    "modelo": final_model,
    "caracteristicas": caracteristicas,
    "unidades": unidades,
    # faixa de cada caracteristica nas visitas do treino: fora dela o painel avisa "fora do dominio"
    "faixas": {c: [round(float(X[c].min()), 2), round(float(X[c].max()), 2)] for c in caracteristicas},
    "praga": praga,
    "estacao": estacao,
    "dados": origem,   # marca: o modelo aprendeu com dados simulados
    "origem": dados["origem"].value_counts().to_dict(),
    "auc_modelo": round(rf_auc, 3),
    "auc_palpite": round(auc_semana, 3),
    "passou_teste": bool(passou),
    "treinado_em": datetime.now().isoformat(timespec="seconds"),
}, arquivo)
print("modelo salvo em", arquivo)

importancia = pd.Series(final_model.feature_importances_, index=caracteristicas).sort_values(ascending=False)
print("\npeso de cada caracteristica:")
print(importancia.round(3).to_string())

if retreinar:
    # retreino agendado: refaz o painel para ele mostrar a data do treino novo
    sys.stdout.flush()
    subprocess.run([sys.executable, "gerar_painel.py"])
    sys.exit()

# risco de hoje: dia seguinte ao ultimo clima do banco (caracteristicas usam ate ontem)
hoje = clima.index.max() + pd.Timedelta(days=1)
ontem = clima.iloc[-1]
novo = pd.DataFrame([[
    ontem["dd_acum"] if hoje.year == ontem.name.year else 0.0,
    clima["temp_media_c"].tail(7).mean(),
    clima["umid"].tail(7).mean(),
    clima["chuva_mm"].tail(7).sum(),
    clima["eto_mm"].tail(7).sum(),
    hoje.day_of_year,
]], columns=caracteristicas)
chance = final_model.predict_proba(novo)[0, 1]
faixa = "alto" if chance >= 0.5 else "medio" if chance >= 0.2 else "baixo"
print("\nrisco para {} (SIMULADO): {:.0%} de chance de ter larva | risco {}".format(hoje.date(), chance, faixa))
print(novo.round(1).to_string(index=False))
