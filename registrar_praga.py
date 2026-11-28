import argparse
import os
import subprocess
import sys
from datetime import date

import pymysql
from db import conectar_pymysql

# registra uma visita de campo (contagem de uma fase da praga na amostra)
# e chamado pelo formulario do painel (via servidor_painel.py) ou direto no terminal:
#   python registrar_praga.py 2026-11-02 3 "pano de batida, talhao 2"
#   python registrar_praga.py 2026-11-02 0 --estacao HYD01 --praga "Hypera postica" --fase larva
fases = ["ovo", "larva", "pupa", "adulto", "nao se aplica"]   # as mesmas do check da tabela observacao_praga

entrada = argparse.ArgumentParser(description="registra uma visita de campo")
entrada.add_argument("data", help="AAAA-MM-DD")
entrada.add_argument("quantidade", help="contagem na amostra; 0 = visitei e nao encontrei praga")
entrada.add_argument("nota", nargs="?", default="", help="ate 200 caracteres")
entrada.add_argument("--estacao", default="HYD01")
entrada.add_argument("--praga", default="Hypera postica", help="nome cientifico, como na tabela praga")
entrada.add_argument("--fase", default="larva", choices=fases)
args = entrada.parse_args()

# validacao: quem chama pelo painel passa por aqui tambem (o servidor nao grava nada sozinho)
try:
    dia = date.fromisoformat(args.data)
    quantidade = int(args.quantidade)
except ValueError:
    sys.exit("a data vai no formato AAAA-MM-DD e a contagem e um numero inteiro")
nota = args.nota.strip()
if quantidade < 0 or dia > date.today() or len(nota) > 200:
    sys.exit("a contagem precisa ser 0 ou mais, a data nao pode estar no futuro e a nota tem ate 200 caracteres")

try:
    # o mesmo banco que o painel le (gerar_painel.py): padrao agrosensea3
    banco = os.environ.get("AGROSENSE_BANCO", "agrosensea3")
    conexao = conectar_pymysql(database=banco)
    cursor = conexao.cursor()
    # estacao e praga so valem se existirem no banco (a lista vem das tabelas estacao e praga)
    cursor.execute("select id_estacao from estacao where codigo = %s", (args.estacao,))
    estacao = cursor.fetchone()
    cursor.execute("select id_praga from praga where nome_cientifico = %s", (args.praga,))
    praga = cursor.fetchone()
    if estacao is None or praga is None:
        sys.exit(f"estacao '{args.estacao}' ou praga '{args.praga}' nao existe no banco")

    # origem 'campo' separa o registro real do simulado; registrado_em e preenchido pelo banco (default)
    # mesmo dia + praga + fase + origem (a chave unica): atualiza a contagem e a nota em vez de duplicar
    cursor.execute(
        """insert into observacao_praga (id_estacao, id_praga, observado_em, estagio, quantidade, origem, nota)
           values (%s, %s, %s, %s, %s, 'campo', %s)
           on duplicate key update quantidade = values(quantidade), nota = values(nota)""",
        (estacao[0], praga[0], dia, args.fase, quantidade, nota or None),
    )
    # o mysql conta 1 linha afetada para insert novo e 2 (ou 0, se nada mudou) para a linha que ja existia
    situacao = "visita registrada" if cursor.rowcount == 1 else "visita atualizada"
    conexao.commit()
    conexao.close()
except pymysql.MySQLError as erro:
    # so a mensagem do banco, sem o traceback (que mostraria a linha da conexao)
    sys.exit(f"o banco recusou o registro: {erro.args[-1]}")
print(f"{situacao}: {dia} | fase {args.fase} | quantidade {quantidade} | {args.praga}", flush=True)

# o registro vira historico: o modelo treina so com dado simulado ate haver visitas de campo suficientes
# (decisao pendente); aqui so refaz o painel, para a visita nova ja aparecer
subprocess.run([sys.executable, "gerar_painel.py"], check=True)
