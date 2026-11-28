import pandas as pd
import pymysql
from db import conectar_pymysql

estacao = "HYD01"
praga = "Hypera postica"

# do csv so entram data e contagem; as colunas metodo, dd_acum e atividade_regra sao da simulacao e ficam de fora
obs = pd.read_csv("observacao_praga_SIMULADO.csv", parse_dates=["observado_em"])

conexao = conectar_pymysql(database="agrosensea3")
cursor = conexao.cursor()

cursor.execute("select id_estacao from estacao where codigo = %s", (estacao,))
id_estacao = cursor.fetchone()[0]
cursor.execute("select id_praga from praga where nome_cientifico = %s", (praga,))
id_praga = cursor.fetchone()[0]

# cada visita simulada conta larvas; origem 'simulado' separa do que vier do campo; sem nota
linhas = [(id_estacao, id_praga, o.observado_em.date(), "larva", int(o.quantidade), "simulado", None)
          for o in obs.itertuples(index=False)]
cursor.executemany(
    """insert into observacao_praga
       (id_estacao, id_praga, observado_em, estagio, quantidade, origem, nota)
       values (%s, %s, %s, %s, %s, %s, %s)
       on duplicate key update quantidade = values(quantidade), nota = values(nota)""",
    linhas,
)
conexao.commit()
print(len(linhas), "visitas enviadas |", round((obs["quantidade"] == 0).mean() * 100), "% sem larva")

cursor.execute("select origem, count(*), min(observado_em), max(observado_em) from observacao_praga group by origem")
print(cursor.fetchall())
conexao.close()
