"""Conexoes MySQL do AgroSense via variaveis locais (Aiven exige TLS)."""

import os
import ssl
from pathlib import Path

from dotenv import load_dotenv

PASTA = Path(__file__).resolve().parent
load_dotenv(PASTA / ".env")


def _config(database=None):
    host = os.getenv("DB_HOST")
    user = os.getenv("DB_USER")
    password = os.getenv("DB_PASSWORD")
    if not host or not user or not password:
        raise RuntimeError("Preencha DB_HOST, DB_USER e DB_PASSWORD no arquivo .env.")

    arquivo_ca = os.getenv("DB_SSL_CA_FILE")
    if not arquivo_ca:
        raise RuntimeError("Defina DB_SSL_CA_FILE com o caminho do certificado CA da Aiven.")
    caminho_ca = Path(arquivo_ca)
    if not caminho_ca.is_absolute():
        caminho_ca = PASTA / caminho_ca
    if not caminho_ca.is_file():
        raise RuntimeError(f"Certificado CA nao encontrado: {caminho_ca}")

    return {
        "host": host,
        "port": int(os.getenv("DB_PORT", "3306")),
        "user": user,
        "password": password,
        "database": database or os.getenv("DB_NAME", "agrosensea3"),
        "ca": str(caminho_ca),
    }


def conectar_pymysql(database=None):
    import pymysql

    config = _config(database)
    contexto_tls = ssl.create_default_context(cafile=config.pop("ca"))
    return pymysql.connect(**config, ssl=contexto_tls, connect_timeout=20, charset="utf8mb4")


def conectar_mysql_connector(database=None):
    import mysql.connector

    config = _config(database)
    ca = config.pop("ca")
    return mysql.connector.connect(
        **config,
        ssl_ca=ca,
        ssl_verify_cert=True,
        ssl_verify_identity=True,
        connection_timeout=20,
    )
