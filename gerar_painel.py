import json
import os
from datetime import datetime, timezone
from urllib.parse import urlencode
from urllib.request import urlopen

import joblib
import pandas as pd
from db import conectar_pymysql

from caracteristicas import caracteristicas_futuras, montar_caracteristicas

# o navegador nao conecta no mysql: este script le o banco e grava os dados dentro do painel.html
estacao = "HYD01"
praga = "Hypera postica"
alerta_praga = 0.50   # alerta de praga = inicio da faixa alta (baixo < 20%, medio de 20% a < 50%, alto >= 50%)
# outro schema (ex.: os casos do teste_regra.sql): set AGROSENSE_BANCO=agrosensea3_teste antes de rodar
banco = os.environ.get("AGROSENSE_BANCO", "agrosensea3")

conexao = conectar_pymysql(database=banco)
cursor = conexao.cursor()

def consulta(sql, parametros=()):
    cursor.execute(sql, parametros)
    return pd.DataFrame(cursor.fetchall(), columns=[c[0] for c in cursor.description])

def lista(serie, casas=3):
    # json nao tem nan: valor vazio vira null
    return [None if pd.isna(v) else round(float(v), casas) for v in serie]

def horarios(serie, formato="%Y-%m-%d %H:%M"):
    return [pd.Timestamp(v).strftime(formato) for v in serie]

# clima diario previsto (open-meteo ensemble, gefs), so para a previsao do risco de praga: nao vai para o banco
# cada medida da open-meteo -> a coluna de clima_diario com a mesma medida e a mesma unidade (c, %, mm)
colunas_previsao = {"temp_max_c": "temperature_2m_max", "temp_min_c": "temperature_2m_min",
                    "temp_media_c": "temperature_2m_mean",
                    "umid_max_pct": "relative_humidity_2m_max", "umid_min_pct": "relative_humidity_2m_min",
                    "chuva_mm": "rain_sum",   # so chuva liquida, como a estacao (a precipitacao total somaria a neve)
                    "eto_mm": "et0_fao_evapotranspiration"}

def previsao_diaria(lat, lon):
    # timezone etc/gmt+7 = utc-7 o ano todo: o dia da previsao e o mesmo dia local de clima_diario
    url = "https://ensemble-api.open-meteo.com/v1/ensemble?" + urlencode({
        "latitude": lat, "longitude": lon, "models": "ncep_gefs025", "forecast_days": 8, "timezone": "Etc/GMT+7",
        "daily": "temperature_2m_max,temperature_2m_min,temperature_2m_mean,relative_humidity_2m_max,"
                 "relative_humidity_2m_min,relative_humidity_2m_mean,rain_sum,et0_fao_evapotranspiration"})
    diario = json.load(urlopen(url, timeout=30))["daily"]
    datas = pd.to_datetime(diario["time"])
    # conta os cenarios em vez de fixar 31: "rain_sum" e o controle (cenario 0), "rain_sum_memberNN" e o cenario NN
    sufixos = [c.removeprefix("rain_sum") for c in diario if c.startswith("rain_sum")]
    cenarios = {0 if s == "" else int(s.removeprefix("_member")):
                pd.DataFrame({coluna: diario[nome + s] for coluna, nome in colunas_previsao.items()},
                             index=datas, dtype=float)
                for s in sufixos}
    return datas[0], cenarios   # datas[0] = hoje no dia da estacao

cursor.execute("select id_estacao, latitude, longitude from estacao where codigo = %s", (estacao,))
id_estacao, lat, lon = cursor.fetchone()

# 1) irrigacao: as 10 avaliacoes mais recentes (a primeira e a decisao atual; o historico inteiro fica na tabela avaliacao)
# fonte unica: os numeros e o motivo vem da avaliacao gravada pela procedure; o painel nao refaz a regra
avaliacoes = consulta(
    """select a.avaliado_em, a.id_previsao_quando, a.recomendacao, e.nome as estado, a.umidade_perfil, a.deplecao_mm,
              a.gatilho_mm, a.folga_mm, a.eto_24h_mm, a.horas_ate_critico,
              a.cenarios_cobrem, a.cenarios_total, a.motivo
       from avaliacao a join estado_solo e on e.id_estado_solo = a.id_estado_solo
       where a.id_estacao = %s order by a.avaliado_em desc limit 10""", (id_estacao,))
avaliacoes["avaliado_em"] = horarios(avaliacoes["avaliado_em"])
avaliacoes = avaliacoes.astype(object).where(avaliacoes.notna(), None)
for coluna in ["umidade_perfil", "deplecao_mm", "gatilho_mm", "folga_mm", "eto_24h_mm", "horas_ate_critico"]:
    avaliacoes[coluna] = [None if v is None else float(v) for v in avaliacoes[coluna]]

# alerta de rega: a ultima avaliacao mandou regar (o painel tambem avisa, em amarelo, quando e "aguardar")
if not avaliacoes.empty and avaliacoes.loc[0, "recomendacao"] == "regar":
    print("ALERTA DE REGA:", avaliacoes.loc[0, "motivo"], "| avaliado em", avaliacoes.loc[0, "avaliado_em"], "UTC")

# 2) solo: parametros em vigor (os mesmos da procedure), perfil (media dos 2 sensores) e cada sensor
param = consulta(
    """select capacidade_campo, ponto_murcha, profundidade_mm, fracao_gatilho, fracao_critica,
              chuva_minima_mm, fator_chuva_efetiva, corte_cenarios
       from parametro_solo where id_estacao = %s and vigente_desde <= utc_timestamp()
       order by vigente_desde desc limit 1""", (id_estacao,)).astype(float).iloc[0]
perfil = consulta(
    "select horario_utc, umidade_perfil from umidade_perfil_hora where id_estacao = %s order by horario_utc",
    (id_estacao,))
# so para o grafico: media das 3 ultimas horas, como a procedure (o ultimo ponto e o valor da avaliacao)
perfil["suavizado"] = perfil["umidade_perfil"].astype(float).rolling(3, min_periods=1).mean().round(3)
sensores = consulta(
    """select l.horario_utc, s.profundidade_solo, l.umidade_solo
       from leitura_solo l join sensor s on s.id_sensor = l.id_sensor
       where s.id_estacao = %s order by l.horario_utc""", (id_estacao,))
sensores = sensores.pivot(index="horario_utc", columns="profundidade_solo", values="umidade_solo")

# 3) clima: diario completo (o filtro de periodo e feito na pagina)
clima = consulta(
    """select data, temp_media_c, temp_max_c, temp_min_c, umid_max_pct, umid_min_pct, chuva_mm, eto_mm
       from clima_diario where id_estacao = %s order by data""", (id_estacao,))
clima["data"] = pd.to_datetime(clima["data"])
clima = clima.set_index("data").astype(float).asfreq("D")

# 4) previsao: a que a ultima avaliacao usou (sem avaliacao ou sem previsao nela, a mais recente).
# vai o total de cada cenario na janela e a chuva hora a hora: o grafico soma so a chuva que chega a tempo
# (o tamanho da janela vem de horas_janela; o painel nao fixa numero de horas)
usada = None if avaliacoes.empty else avaliacoes.loc[0, "id_previsao_quando"]
usada = None if usada is None else int(usada)
previsao = consulta(
    """select id_previsao_quando, buscada_em, modelo, inicio_janela_utc, horas_janela from previsao_quando
       where id_estacao = %s and (%s is null or id_previsao_quando = %s)
       order by inicio_janela_utc desc limit 1""", (id_estacao, usada, usada))
pacote_previsao = None
if not previsao.empty:
    p = previsao.iloc[0]
    dados = consulta("""select cenario, horario_utc, chuva_mm from previsao_dados where id_previsao_quando = %s
                        order by cenario, horario_utc""", (int(p["id_previsao_quando"]),))
    dados["chuva_mm"] = dados["chuva_mm"].astype(float)
    # hora de cada valor na janela (1 = primeira hora), a mesma conta do timestampdiff da procedure
    dados["hora"] = (dados["horario_utc"] - p["inicio_janela_utc"]) // pd.Timedelta(hours=1)
    por_hora = dados.pivot(index="cenario", columns="hora", values="chuva_mm")
    total = dados.groupby("cenario")["chuva_mm"].sum()
    pacote_previsao = {
        "modelo": p["modelo"], "inicio": horarios([p["inicio_janela_utc"]])[0],
        "buscada_em": horarios([p["buscada_em"]])[0], "horas": int(p["horas_janela"]),
        "cenarios": [int(c) for c in total.index], "total": lista(total, 2),
        "hora": [int(h) for h in por_hora.columns], "chuva_hora": [lista(por_hora.loc[c], 2) for c in total.index],
    }

# 4b) conferencia: a ultima previsao cuja janela ja terminou x a chuva medida na estacao no mesmo periodo.
# cada previsao usa a propria janela (horas_janela; as antigas tem janela menor) e so o periodo que ela cobre
conferida = consulta(
    """select id_previsao_quando, inicio_janela_utc, horas_janela from previsao_quando
       where id_estacao = %s and inicio_janela_utc + interval horas_janela hour <=
             (select max(horario_utc) from leitura_clima where id_estacao = %s)
       order by inicio_janela_utc desc limit 1""", (id_estacao, id_estacao))
pacote_conferencia = None
if not conferida.empty:
    q = conferida.iloc[0]
    fim = q["inicio_janela_utc"] + pd.Timedelta(hours=int(q["horas_janela"]))
    prevista = consulta("""select cenario, sum(chuva_mm) as total from previsao_dados
                           where id_previsao_quando = %s and horario_utc > %s and horario_utc <= %s
                           group by cenario""",
                        (int(q["id_previsao_quando"]), q["inicio_janela_utc"].to_pydatetime(),
                         fim.to_pydatetime()))["total"].astype(float)
    cursor.execute("""select sum(chuva_mm), count(chuva_mm) from leitura_clima
                      where id_estacao = %s and horario_utc > %s and horario_utc <= %s""",
                   (id_estacao, q["inicio_janela_utc"].to_pydatetime(), fim.to_pydatetime()))
    medida, horas_medidas = cursor.fetchone()
    pacote_conferencia = {
        "inicio": horarios([q["inicio_janela_utc"]])[0], "fim": horarios([fim])[0], "horas": int(q["horas_janela"]),
        "mediana": round(prevista.median(), 2), "minimo": round(prevista.min(), 2), "maximo": round(prevista.max(), 2),
        "medida": None if medida is None else round(float(medida), 2), "horas_medidas": int(horas_medidas),
    }

# 5) praga: mesmas caracteristicas do modelo_gorgulho.py, para todos os dias + o dia de hoje
cursor.execute("select nome_comum from praga where nome_cientifico = %s", (praga,))
nome_praga = (cursor.fetchone() or [None])[0]
obs = consulta(
    """select o.observado_em, o.quantidade, o.origem, o.nota
       from observacao_praga o join praga p on p.id_praga = o.id_praga
       where o.id_estacao = %s and p.nome_cientifico = %s and o.estagio = 'larva'
       order by o.observado_em""", (id_estacao, praga))
# visitas de campo de todas as fases (formulario do painel), da mais nova para a mais antiga; o modelo so usa larva
campo = consulta(
    """select o.observado_em, o.estagio, o.quantidade, o.nota
       from observacao_praga o join praga p on p.id_praga = o.id_praga
       where o.id_estacao = %s and p.nome_cientifico = %s and o.origem = 'campo'
       order by o.observado_em desc, o.estagio""", (id_estacao, praga))
conexao.close()

# num banco sem a praga ou sem clima (ex.: o schema de teste da regra), a pagina de pragas fica vazia
pacote_praga = None
if nome_praga and not clima.empty:
    pacote = joblib.load("modelo_gorgulho.joblib")
    modelo, features = pacote["modelo"], pacote["caracteristicas"]

    hoje = clima.index.max() + pd.Timedelta(days=1)
    # as 6 caracteristicas de cada dia (a conta fica no caracteristicas.py, igual a do modelo_gorgulho.py)
    car = montar_caracteristicas(clima, hoje, features).dropna()
    risco = modelo.predict_proba(car)[:, 1]
    # o risco de hoje e o do ultimo dia com as caracteristicas completas; fora da epoca das visitas
    # o painel mostra a chance que o modelo da do mesmo jeito
    # dados insuficientes: faltam dias de clima e o ultimo dia com as caracteristicas completas nao e hoje
    insuficiente = car.index[-1] != hoje
    hoje = car.index[-1]
    # fora do dominio: o clima de hoje sai das faixas vistas no treino (o modelo esta extrapolando)
    fora = [f for f, (minimo, maximo) in pacote["faixas"].items() if not minimo <= car[f].iloc[-1] <= maximo]

    # alerta: so com o risco de hoje (o unico calculado so com clima medido; a previsao dos 7 dias nao acende alerta)
    if risco[-1] >= alerta_praga:
        print(f"ALERTA DE PRAGA: {risco[-1]:.0%} de chance de achar praga em {hoje:%Y-%m-%d} (a partir de {alerta_praga:.0%})")

    # 5b) previsao do risco nos proximos 7 dias: o mesmo modelo, com o clima previsto (cenarios do gefs) nos dias
    # que a estacao ainda nao mediu, inclusive hoje (a estacao so publica o dia depois que ele termina)
    # se a open-meteo falhar, a tira mostra "previsao indisponivel" e o resto do painel sai normalmente
    try:
        hoje_estacao, cenarios = previsao_diaria(lat, lon)
        dias_tira = pd.date_range(hoje_estacao + pd.Timedelta(days=1), periods=7)   # de amanha a daqui a 7 dias
        futuro = caracteristicas_futuras(clima, cenarios, dias_tira, features).dropna()
        dias_previsao = []
        for dia in dias_tira:
            do_dia = futuro[futuro.index.get_level_values("data") == dia]   # um cenario por linha
            if do_dia.empty:   # dados insuficientes: nenhum cenario com as 6 caracteristicas completas
                dias_previsao.append({"data": f"{dia:%Y-%m-%d}", "cenarios": 0, "mediana": None,
                                      "minimo": None, "maximo": None, "fora": []})
                continue
            chance = pd.Series(modelo.predict_proba(do_dia)[:, 1])
            dias_previsao.append({
                "data": f"{dia:%Y-%m-%d}", "cenarios": len(do_dia), "mediana": round(float(chance.median()), 3),
                "minimo": round(float(chance.min()), 3), "maximo": round(float(chance.max()), 3),
                # fora do dominio: em algum cenario, a caracteristica sai da faixa do treino (menor e maior valor)
                "fora": [[f, round(float(do_dia[f].min()), 1), round(float(do_dia[f].max()), 1), minimo, maximo]
                         for f, (minimo, maximo) in pacote["faixas"].items()
                         if not do_dia[f].between(minimo, maximo).all()],
            })
        previsao_praga = {"hoje": f"{hoje_estacao:%Y-%m-%d}", "cenarios": len(cenarios), "modelo": "ncep_gefs025",
                          "buscada_em": datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M"), "dias": dias_previsao}
        print(f"previsao do risco de praga: {dias_tira[0]:%Y-%m-%d} a {dias_tira[-1]:%Y-%m-%d}, {len(cenarios)} cenarios")
    except Exception as erro:
        previsao_praga = {"erro": str(erro)}
        print("previsao do risco de praga indisponivel:", erro)

    pacote_praga = {
        "nome": nome_praga, "cientifico": praga,
        "hoje": f"{hoje:%Y-%m-%d}", "alerta": alerta_praga,
        "insuficiente": bool(insuficiente),
        "fora": [[f, round(float(car[f].iloc[-1]), 1), *pacote["faixas"][f]] for f in fora],
        "data": horarios(car.index, "%Y-%m-%d"), "risco": lista(risco), "dd_acum_hoje": round(car["dd_acum"].iloc[-1]),
        "previsao": previsao_praga,
        "treinado_em": pacote["treinado_em"], "origem": pacote["origem"],
        "features": features, "peso": lista(modelo.feature_importances_),
        "obs_data": horarios(obs["observado_em"], "%Y-%m-%d"), "obs_quantidade": [int(q) for q in obs["quantidade"]],
        "obs_origem": list(obs["origem"]),
        # visitas registradas no campo (formulario do painel): data, fase, quantidade e nota (sem nota = null, nao nan)
        "campo": [[f"{d:%Y-%m-%d}", fase, int(q), None if pd.isna(n) else n]
                  for d, fase, q, n in campo.itertuples(index=False)],
    }

# 6) tudo junto num json, colocado no lugar de __DADOS__ no modelo da pagina
painel = {
    "gerado_em": datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M"),   # utc, como o resto do banco
    "banco": banco, "estacao": estacao,
    "avaliacoes": avaliacoes.to_dict("records"),
    "parametro": param.to_dict(),
    "solo": {
        "horario": horarios(perfil["horario_utc"]), "perfil": lista(perfil["umidade_perfil"]),
        "suavizado": lista(perfil["suavizado"]),
        "horario_sensor": horarios(sensores.index),
        "sensores": {f'sensor {p}"': lista(sensores[p]) for p in sensores.columns},
    },
    "clima": {
        "data": horarios(clima.index, "%Y-%m-%d"),
        "temp_max": lista(clima["temp_max_c"], 2), "temp_media": lista(clima["temp_media_c"], 2),
        "temp_min": lista(clima["temp_min_c"], 2), "chuva": lista(clima["chuva_mm"], 2),
        "eto": lista(clima["eto_mm"], 2),
    },
    "previsao": pacote_previsao,
    "conferencia": pacote_conferencia,
    "praga": pacote_praga,
}

with open("painel_modelo.html", encoding="utf-8") as arquivo:
    pagina = arquivo.read()
# "</" dentro do json fecharia a tag <script> antes da hora
dados_json = json.dumps(painel, ensure_ascii=False).replace("</", "<\\/")
with open("painel.html", "w", encoding="utf-8") as arquivo:
    arquivo.write(pagina.replace("__DADOS__", dados_json))
print("painel.html gerado:", round(len(dados_json) / 1024), "kb de dados")
