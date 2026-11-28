import numpy as np
import pandas as pd

# as 6 caracteristicas do modelo do gorgulho (mesma conta do modelo_gorgulho.py), num lugar so:
# o gerar_painel.py usa no risco de hoje, na curva do ano e na previsao dos proximos 7 dias
base = (48 - 32) / 1.8   # graus-dia, base 48 f (= 8,89 c)


def montar_caracteristicas(clima, hoje, features):
    # clima: um dia por linha (indice = data), com as colunas de clima_diario; devolve um dia por linha ate "hoje"
    # cada dia so usa os dias ANTERIORES a ele (shift(1), como no treino); dia sem dado suficiente fica vazio
    dias = clima.reindex(pd.date_range(clima.index.min(), hoje))
    dias[["temp_max_c", "temp_min_c"]] = dias[["temp_max_c", "temp_min_c"]].interpolate(limit=5, limit_area="inside")
    minima = dias["temp_min_c"].clip(lower=base)
    dias["dd"] = np.where(dias["temp_max_c"] > base, (dias["temp_max_c"] + minima) / 2 - base, 0.0)
    dias["dd_acum"] = dias.groupby(dias.index.year)["dd"].cumsum()
    dias["umid"] = (dias["umid_max_pct"] + dias["umid_min_pct"]) / 2

    anterior = dias.shift(1)
    car = pd.DataFrame(index=dias.index)
    car["dd_acum"] = anterior["dd_acum"]
    if hoje.day_of_year == 1:   # ano novo: a soma dos graus-dia recomeca do zero
        car.loc[hoje, "dd_acum"] = 0.0
    car["temp_7"] = anterior["temp_media_c"].rolling(7, min_periods=4).mean()
    car["umid_7"] = anterior["umid"].rolling(7, min_periods=4).mean()
    car["chuva_7"] = anterior["chuva_mm"].rolling(7, min_periods=4).sum()
    car["eto_7"] = anterior["eto_mm"].rolling(7, min_periods=4).sum()
    car["dia_ano"] = dias.index.day_of_year
    return car[features]


def caracteristicas_futuras(clima, cenarios, dias, features):
    # clima: os dias medidos (clima_diario); cenarios: {numero do cenario: clima diario previsto, mesmas colunas}
    # dias: os dias da tira. o dia medido sempre ganha: o previsto so entra depois do ultimo dia medido
    tabelas = {}
    for cenario, previsto in cenarios.items():
        junto = pd.concat([clima, previsto.loc[previsto.index > clima.index.max(), clima.columns]]).asfreq("D")
        car = montar_caracteristicas(junto, dias[-1], features).loc[dias]
        # mesma regra do risco de hoje: no 1o de janeiro a soma dos graus-dia recomeca do zero
        car.loc[car.index.day_of_year == 1, "dd_acum"] = 0.0
        tabelas[cenario] = car
    return pd.concat(tabelas, names=["cenario", "data"])
