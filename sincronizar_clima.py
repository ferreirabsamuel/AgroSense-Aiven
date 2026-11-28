import json
import subprocess
import sys
from datetime import date, datetime, timedelta, timezone
from urllib.error import HTTPError
from urllib.request import urlopen

import pandas as pd
import pymysql
from db import conectar_pymysql

estacao = "HYD01"          # codigo da estacao na coagmet; o id_estacao vem da tabela estacao
coagmet = "https://coagmet.colostate.edu/data"
horas_janela = 72          # a regra de rega usa a chuva prevista nas proximas 72 h
modelo = "ncep_gefs025"    # gefs 0,25 grau na open-meteo ensemble; "gfs025" e o nome antigo do mesmo modelo
horas_busca = 48           # toda rodada pede de novo as ultimas 48 h: se uma rodada falhar, a seguinte recupera
horas_frescor = 8          # so avalia a rega se a ultima umidade dos 2 sensores tiver menos de 8 h

conexao = conectar_pymysql(database="agrosensea3")
cursor = conexao.cursor()
falhas = []   # fontes que deram erro nesta rodada

def registrar(fonte, texto):
    # o rodar_coleta.bat manda esta saida para o sincronizacao.log; cada linha leva data/hora (utc) e a fonte
    print(f"{datetime.now(timezone.utc):%Y-%m-%d %H:%M:%S} utc | {fonte} | {texto}", flush=True)

def falhou(fonte, erro):
    # desfaz o que a fonte gravou pela metade e segue para a proxima: o erro de uma nao derruba as outras
    conexao.rollback()
    falhas.append(fonte)
    registrar(fonte, f"ERRO: {erro}")

def sem_publicacao(erro):
    # a coagmet responde 400 quando nenhuma hora do intervalo foi publicada: nao e falha do script
    return isinstance(erro, HTTPError) and erro.code == 400

def numero(serie, fonte, nome):
    # -999 (sem dado da coagmet), vazio ou texto viram vazio (null no banco): nunca inventar valor
    # quantos -999 vieram vai para o log, com a fonte e a coluna
    serie = pd.to_numeric(serie, errors="coerce")
    sem_dado = serie <= -999
    if sem_dado.any():
        registrar(fonte, f"{nome}: {int(sem_dado.sum())} valor(es) -999 (sem dado da coagmet) gravado(s) vazio(s)")
    return serie.mask(sem_dado)

def faixa(serie, minimo, maximo, fonte, nome):
    # valor fora da faixa fisica vira vazio e vai para o log (o check do banco recusaria a linha inteira)
    fora = serie.notna() & ((serie < minimo) | (serie > maximo))
    if fora.any():
        registrar(fonte, f"{nome} fora de {minimo} a {maximo}: {list(serie[fora])} gravado(s) vazio(s)")
    return serie.mask(fora)

def sem_nan(tabela):
    return tabela.astype(object).where(tabela.notna(), None)

cursor.execute("select id_estacao, latitude, longitude, fuso_utc from estacao where codigo = %s", (estacao,))
id_estacao, lat, lon, fuso_utc = cursor.fetchone()
codigo = estacao.lower()
# a coagmet responde no horario local da estacao (mst, utc-7 o ano todo): soma 7 h para gravar em utc
fuso = timedelta(hours=-int(fuso_utc[:3]))   # '-07:00' -> 7 h
agora = datetime.now(timezone.utc).replace(tzinfo=None, minute=0, second=0, microsecond=0)

def ler_coagmet(caminho, inicio, fim, campos):
    # header=yes manda 2 linhas de cabecalho (nome e unidade): a segunda e pulada
    url = (f"{coagmet}/{caminho}/{codigo}.csv?header=yes&dateFmt=iso&units=m"
           f"&from={inicio}&to={fim}&fields={campos}")
    return pd.read_csv(url, skiprows=[1])

# 0) coordenadas: a previsao precisa delas; se estiverem vazias no banco, vem da coagmet
if lat is None or lon is None:
    meta = json.load(urlopen(f"{coagmet}/metadata.json?stations={codigo}"))[codigo]
    lat, lon = meta["lat"], meta["lon"]
    cursor.execute("update estacao set latitude = %s, longitude = %s where id_estacao = %s", (lat, lon, id_estacao))
    conexao.commit()
    registrar("estacao", f"coordenadas gravadas: {lat}, {lon}")

# 1) clima_diario: do ultimo dia do banco ate ontem (dia local da estacao, mst); a coagmet atrasa pelo menos 1 dia
try:
    cursor.execute("select max(data) from clima_diario where id_estacao = %s", (id_estacao,))
    ultimo_dia = cursor.fetchone()[0] or date(2012, 1, 1)
    inicio = ultimo_dia - timedelta(days=3)   # refaz 3 dias: a coagmet as vezes corrige o dado depois
    ontem = (agora - fuso).date() - timedelta(days=1)
    if inicio <= ontem:
        dia = ler_coagmet("daily", inicio, ontem, "tAvg,tMax,tMin,rhMax,rhMin,precip,etoASCE")
        dados = sem_nan(pd.DataFrame({
            "data": pd.to_datetime(dia["Date"]).dt.date,
            "temp_media_c": numero(dia["Avg Temp"], "clima diario", "temperatura media"),
            "temp_max_c": numero(dia["Max Temp"], "clima diario", "temperatura maxima"),
            "temp_min_c": numero(dia["Min Temp"], "clima diario", "temperatura minima"),
            # a umidade do ar vem de 0 a 1 mesmo em metrico; passa um pouco de 1 as vezes, por isso o teto de 100
            "umid_max_pct": faixa((numero(dia["RH Max"], "clima diario", "umidade maxima") * 100).clip(upper=100).round(2),
                                  0, 100, "clima diario", "umidade"),
            "umid_min_pct": faixa((numero(dia["RH Min"], "clima diario", "umidade minima") * 100).clip(upper=100).round(2),
                                  0, 100, "clima diario", "umidade"),
            "chuva_mm": faixa(numero(dia["Liquid Precip"], "clima diario", "chuva"), 0, float("inf"), "clima diario", "chuva"),
            "eto_mm": numero(dia["ASCE ETo"], "clima diario", "eto"),
        }))
        # upsert: dia repetido so atualiza; coluna que chegou vazia guarda o valor antigo (coalesce)
        cursor.executemany(
            """insert into clima_diario
               (id_estacao, data, temp_media_c, temp_max_c, temp_min_c, umid_max_pct, umid_min_pct, chuva_mm, eto_mm)
               values (%s, %s, %s, %s, %s, %s, %s, %s, %s)
               on duplicate key update
               temp_media_c = coalesce(values(temp_media_c), temp_media_c),
               temp_max_c = coalesce(values(temp_max_c), temp_max_c),
               temp_min_c = coalesce(values(temp_min_c), temp_min_c),
               umid_max_pct = coalesce(values(umid_max_pct), umid_max_pct),
               umid_min_pct = coalesce(values(umid_min_pct), umid_min_pct),
               chuva_mm = coalesce(values(chuva_mm), chuva_mm),
               eto_mm = coalesce(values(eto_mm), eto_mm)""",
            [(id_estacao, *linha) for linha in dados.itertuples(index=False, name=None)],
        )
        conexao.commit()
        registrar("clima diario", f"{len(dados)} dias de {inicio} a {ontem} (dia local, mst)")
except Exception as erro:
    if sem_publicacao(erro):
        registrar("clima diario", f"nenhum dia publicado de {inicio} a {ontem}")
    else:
        falhou("clima diario", erro)

# 2) leitura_clima: chuva e eto de hora em hora
try:
    cursor.execute("select max(horario_utc) from leitura_clima where id_estacao = %s", (id_estacao,))
    ultima = cursor.fetchone()[0] or agora - timedelta(days=7)   # primeira rodada: 7 dias
    desde = min(ultima, agora - timedelta(hours=horas_busca))     # buraco maior que 48 h: busca desde a ultima hora
    hora = ler_coagmet("hourly", f"{desde - fuso:%Y-%m-%dT%H:%M}", f"{agora - fuso:%Y-%m-%dT%H:%M}", "precip,hourlyETo")
    dados = sem_nan(pd.DataFrame({
        "horario_utc": pd.to_datetime(hora["Date and Time"]) + fuso,   # mst -> utc
        "chuva_mm": faixa(numero(hora["Liquid Precip"], "clima horario", "chuva"), 0, float("inf"), "clima horario", "chuva"),
        # eto negativa (madrugada) fica como veio: a regra de rega trata como 0
        "eto_mm": numero(hora["Hourly ETo"], "clima horario", "eto"),
    }))
    cursor.executemany(
        """insert into leitura_clima (id_estacao, horario_utc, chuva_mm, eto_mm) values (%s, %s, %s, %s)
           on duplicate key update chuva_mm = coalesce(values(chuva_mm), chuva_mm),
                                   eto_mm = coalesce(values(eto_mm), eto_mm)""",
        [(id_estacao, *linha) for linha in dados.itertuples(index=False, name=None)],
    )
    conexao.commit()
    registrar("clima horario", f"{len(dados)} horas de {desde:%Y-%m-%d %H:%M} a {agora:%Y-%m-%d %H:%M} utc "
                               "(hora repetida so atualiza)")
except Exception as erro:
    if sem_publicacao(erro):
        registrar("clima horario", f"nenhuma hora publicada desde {desde:%Y-%m-%d %H:%M} utc")
    else:
        falhou("clima horario", erro)

# 3) leitura_solo: umidade de cada sensor, de hora em hora
# usa json porque as chaves (vwc4, vwc24) seguem a profundidade do sensor; no csv o rotulo do sensor fundo muda
def valor(v):
    # -999 (sem dado), vazio ou texto viram none
    try:
        v = float(v)
    except (TypeError, ValueError):
        return None
    return None if v <= -999 else v

def menos_999(v):
    # so para o log: conta os -999 (sem dado) que viraram vazio
    try:
        return float(v) <= -999
    except (TypeError, ValueError):
        return False

try:
    cursor.execute("select id_sensor, profundidade_solo from sensor where id_estacao = %s", (id_estacao,))
    sensores = cursor.fetchall()
    cursor.execute("""select max(l.horario_utc) from leitura_solo l join sensor s on s.id_sensor = l.id_sensor
                      where s.id_estacao = %s""", (id_estacao,))
    ultima = cursor.fetchone()[0] or agora - timedelta(days=7)
    desde = min(ultima, agora - timedelta(hours=horas_busca))
    url = (f"{coagmet}/hourly/soilmoisture/{codigo}.json?units=m"
           f"&from={desde - fuso:%Y-%m-%dT%H:%M}&to={agora - fuso:%Y-%m-%dT%H:%M}")
    solo = json.load(urlopen(url))
    if solo.get("tzOffset") != fuso_utc:   # trava: so soma as 7 h se a coagmet respondeu mesmo em mst
        raise ValueError(f"a coagmet respondeu no fuso {solo.get('tzOffset')}, e o banco espera {fuso_utc}")
    linhas, sem_dado = [], 0
    for i, texto in enumerate(solo.get("time", [])):
        if not texto:   # hora ainda nao publicada vem como ""
            continue
        horario = datetime.fromisoformat(texto) + fuso   # mst -> utc
        for id_sensor, profundidade in sensores:
            brutos = [solo[campo + str(profundidade)][i] for campo in ("vwc", "ec", "st")]
            sem_dado += sum(1 for v in brutos if menos_999(v))
            umidade, condutividade, temperatura = [valor(v) for v in brutos]
            if umidade is not None and not 0 <= umidade <= 1:
                registrar("solo", f"umidade {umidade} fora de 0 a 1 (sensor de {profundidade} pol, {horario} utc): gravada vazia")
                umidade = None
            linhas.append((id_sensor, umidade, condutividade, temperatura, horario))
    if sem_dado:
        registrar("solo", f"{sem_dado} valor(es) -999 (sem dado da coagmet) gravado(s) vazio(s)")
    cursor.executemany(
        """insert into leitura_solo (id_sensor, umidade_solo, condutividade, temperatura_solo, horario_utc)
           values (%s, %s, %s, %s, %s)
           on duplicate key update umidade_solo = coalesce(values(umidade_solo), umidade_solo),
                                   condutividade = coalesce(values(condutividade), condutividade),
                                   temperatura_solo = coalesce(values(temperatura_solo), temperatura_solo)""",
        linhas,
    )
    conexao.commit()
    registrar("solo", f"{len(linhas) // len(sensores)} horas x {len(sensores)} sensores desde "
                      f"{desde:%Y-%m-%d %H:%M} utc (hora repetida so atualiza)")
except Exception as erro:
    if sem_publicacao(erro):
        registrar("solo", f"nenhuma hora publicada desde {desde:%Y-%m-%d %H:%M} utc")
    else:
        falhou("solo", erro)

# 4) previsao: chuva hora a hora em cada cenario do gefs (open-meteo ensemble)
# uma previsao por janela: rodar duas vezes na mesma hora nao grava de novo (a previsao passada nao se recupera)
try:
    cursor.execute("""select count(*) from previsao_quando
                      where id_estacao = %s and modelo = %s and inicio_janela_utc = %s""", (id_estacao, modelo, agora))
    if cursor.fetchone()[0] > 0:
        registrar("previsao", f"ja existe para a janela de {agora:%Y-%m-%d %H:%M} utc")
    else:
        url = (f"https://ensemble-api.open-meteo.com/v1/ensemble?latitude={lat}&longitude={lon}"
               f"&hourly=precipitation&models={modelo}&forecast_hours={horas_janela + 1}&timezone=UTC")
        previsao = json.load(urlopen(url))["hourly"]
        horarios = pd.to_datetime(previsao["time"])
        # cada valor e a chuva da hora ANTERIOR ao horario, por isso a janela e (agora, agora + horas_janela].
        # a open-meteo comeca na hora atual (a chuva da hora que ja passou, fora da janela): por isso pede
        # horas_janela + 1 horas; com forecast_hours=72 ficariam so 71 horas dentro da janela
        dentro = (horarios > agora) & (horarios <= agora + timedelta(hours=horas_janela))
        # conta as chaves em vez de fixar 31: "precipitation" e o controle (cenario 0), "..._memberNN" e o cenario NN
        cenarios = [c for c in previsao if c.startswith("precipitation")]

        cursor.execute(
            """insert into previsao_quando (id_estacao, buscada_em, modelo, inicio_janela_utc, horas_janela)
               values (%s, %s, %s, %s, %s)""",
            (id_estacao, datetime.now(timezone.utc).replace(tzinfo=None, microsecond=0), modelo, agora, horas_janela),
        )
        id_previsao = cursor.lastrowid

        linhas, negativas = [], 0
        for coluna in cenarios:
            cenario = 0 if coluna == "precipitation" else int(coluna.split("member")[1])
            for horario, chuva in zip(horarios[dentro], pd.Series(previsao[coluna])[dentro]):
                chuva = None if pd.isna(chuva) else float(chuva)
                if chuva is not None and chuva < 0:
                    negativas, chuva = negativas + 1, None
                linhas.append((id_previsao, cenario, horario.to_pydatetime(), chuva))
        if negativas:
            registrar("previsao", f"{negativas} hora(s) com chuva negativa gravada(s) vazia(s)")
        cursor.executemany(
            "insert into previsao_dados (id_previsao_quando, cenario, horario_utc, chuva_mm) values (%s, %s, %s, %s)",
            linhas,
        )
        conexao.commit()
        registrar("previsao", f"{len(cenarios)} cenarios x {int(dentro.sum())} horas = {len(linhas)} linhas")
except Exception as erro:
    falhou("previsao", erro)

# 5) regra de rega: so avalia com dado fresco; a procedure grava a decisao na avaliacao
try:
    cursor.execute("select max(horario_utc) from umidade_perfil_hora where id_estacao = %s", (id_estacao,))
    ultima_umidade = cursor.fetchone()[0]   # ultima hora com os 2 sensores
    idade = datetime.now(timezone.utc).replace(tzinfo=None) - ultima_umidade if ultima_umidade else None
    # uma avaliacao por janela (como a previsao): rodar de novo na mesma hora nao repete linha no historico
    cursor.execute("""select count(*) from avaliacao a
                      join previsao_quando p on p.id_previsao_quando = a.id_previsao_quando
                      where a.id_estacao = %s and p.inicio_janela_utc = %s""", (id_estacao, agora))
    ja_existe = cursor.fetchone()[0] > 0
    if idade is None or idade >= timedelta(hours=horas_frescor):
        registrar("avaliacao", f"dado desatualizado: a ultima umidade com os 2 sensores e de {ultima_umidade} utc "
                               f"(limite de {horas_frescor} h); nenhuma avaliacao nova gravada")
    elif ja_existe:
        registrar("avaliacao", f"ja existe para a janela de {agora:%Y-%m-%d %H:%M} utc")
    else:
        cursor.execute("call avaliar_rega(%s)", (estacao,))
        decisao = dict(zip([c[0] for c in cursor.description], cursor.fetchone()))
        conexao.commit()
        registrar("avaliacao", f"{decisao['recomendacao'].upper()} | solo {decisao['estado']} | {decisao['motivo']}")
except pymysql.err.IntegrityError as erro:
    # avaliacao tem unique (id_estacao, avaliado_em): duas chamadas no mesmo segundo dao o erro 1062
    if erro.args[0] == 1062:
        conexao.rollback()
        registrar("avaliacao", "ja existe para a janela (avaliacao gravada no mesmo segundo)")
    else:
        falhou("avaliacao", erro)
except Exception as erro:
    falhou("avaliacao", erro)
conexao.close()

# 6) painel: refeito a cada rodada, mesmo se alguma fonte falhou, para os alertas mostrarem o que ha no banco
sys.stdout.flush()   # o que ja foi impresso sai antes do texto do gerar_painel.py (log na ordem)
if subprocess.run([sys.executable, "gerar_painel.py"]).returncode != 0:
    falhas.append("painel")
    registrar("painel", "ERRO: o gerar_painel.py terminou com erro (veja acima)")

# codigo de saida diferente de 0 avisa o agendador do windows que a rodada teve falha
if falhas:
    registrar("fim", "rodada com falha em: " + ", ".join(falhas))
    sys.exit(1)
registrar("fim", "rodada completa")
