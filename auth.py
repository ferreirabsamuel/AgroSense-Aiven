import os
from getpass import getpass

import bcrypt
import mysql.connector
from db import conectar_mysql_connector

# login do agrosense: cadastro e autenticacao na tabela usuarios (sql/schema.sql)
# a senha nunca e gravada, so o hash do bcrypt. o usuario do mysql vem do ambiente (o administrador agrosense_adm):
#   DB_USER e DB_PASSWORD (obrigatorias: sem padrao root nem senha vazia),
#   DB_HOST (padrao localhost), DB_NAME (padrao agrosensea3)

PERFIS = ("administrador", "tecnico", "consulta")   # do que pode mais para o que pode menos


def _obrigatoria(nome):
    valor = os.getenv(nome)
    if not valor:
        raise RuntimeError(f"Defina a variável de ambiente {nome}.")
    return valor


def get_connection():
    return conectar_mysql_connector()


def registrar_usuario(nome, email, senha, perfil="consulta"):
    """Cadastra um usuário. Devolve True se gravou e False se o e-mail já está cadastrado."""
    nome = nome.strip()
    if not nome or len(nome) > 100:
        raise ValueError("O nome deve ter de 1 a 100 caracteres.")
    email = email.strip().lower()   # o mesmo e-mail com maiusculas e o mesmo usuario
    if "@" not in email or len(email) > 255:
        raise ValueError("E-mail inválido.")
    if perfil not in PERFIS:
        raise ValueError("Perfil inválido.")
    if len(senha) < 8:
        raise ValueError("A senha deve ter pelo menos 8 caracteres.")
    if len(senha.encode("utf-8")) > 72:   # o bcrypt recusa senha acima de 72 bytes (letra com acento vale 2)
        raise ValueError("A senha deve ter no máximo 72 bytes.")

    senha_hash = bcrypt.hashpw(senha.encode("utf-8"), bcrypt.gensalt()).decode("utf-8")
    conexao = get_connection()
    try:
        cursor = conexao.cursor()
        cursor.execute("insert into usuarios (nome, email, senha_hash, perfil) values (%s, %s, %s, %s)",
                       (nome, email, senha_hash, perfil))
        conexao.commit()
        return True
    except mysql.connector.IntegrityError as erro:
        if erro.errno == 1062:   # entrada duplicada no unique do e-mail: ja cadastrado
            return False
        raise   # qualquer outro erro de integridade aparece como erro, para nao enganar
    finally:
        conexao.close()


def autenticar(email, senha):
    """Devolve os dados do usuário (sem o hash) se o e-mail e a senha conferem e ele está ativo; senão None."""
    if len(senha.encode("utf-8")) > 72:   # nenhuma senha cadastrada passa de 72 bytes (e o bcrypt recusaria)
        return None
    conexao = get_connection()
    try:
        cursor = conexao.cursor(dictionary=True)
        cursor.execute("select id, nome, email, senha_hash, perfil, ativo from usuarios where email = %s",
                       (email.strip().lower(),))
        usuario = cursor.fetchone()
        if usuario is None or not usuario["ativo"]:
            return None
        if not bcrypt.checkpw(senha.encode("utf-8"), usuario.pop("senha_hash").encode("utf-8")):
            return None
        cursor.execute("update usuarios set ultimo_login = now() where id = %s", (usuario["id"],))
        conexao.commit()
        return usuario
    finally:
        conexao.close()


if __name__ == "__main__":
    # teste pelo terminal; a senha e digitada sem aparecer na tela
    while True:
        opcao = input("\n1 - Entrar\n2 - Cadastrar\n0 - Sair\nOpção: ").strip()
        if opcao == "0":
            break
        if opcao not in ("1", "2"):
            print("Opção inválida.")
            continue
        email = input("E-mail: ")
        if opcao == "1":
            usuario = autenticar(email, getpass("Senha: "))
            print(f"Bem-vindo, {usuario['nome']} (perfil {usuario['perfil']})." if usuario
                  else "E-mail ou senha incorretos.")
            continue
        nome = input("Nome: ")
        senha = getpass("Senha (8 caracteres ou mais): ")
        if senha != getpass("Repita a senha: "):
            print("As senhas não conferem.")
            continue
        perfil = input("Perfil (administrador/tecnico/consulta) [consulta]: ").strip() or "consulta"
        try:
            print("Usuário cadastrado." if registrar_usuario(nome, email, senha, perfil) else "E-mail já cadastrado.")
        except ValueError as erro:
            print(erro)
