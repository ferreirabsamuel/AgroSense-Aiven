from getpass import getpass

import pymysql

# cria os 3 usuarios do mysql, um por perfil do sql/perfis_acesso.sql (rode esse arquivo antes)
# cada senha e digitada aqui: nao aparece na tela e nao e gravada em arquivo nenhum
# uso: .venv\Scripts\python criar_usuarios_mysql.py   (rodar de novo troca a senha de quem ja existe)
usuarios = {"agrosense_adm": "agrosense_admin", "agrosense_col": "agrosense_coleta", "agrosense_ler": "agrosense_leitura"}


def criar(cursor, usuario, papel, senha, host):
    # o papel ja vem ativo ao entrar (default role): o usuario nao precisa rodar "set role"
    cursor.execute("select count(*) from mysql.user where user = %s and host = %s", (usuario, host))
    acao = "alter" if cursor.fetchone()[0] else "create"
    cursor.execute(f"{acao} user %s@%s identified by %s", (usuario, host, senha))
    cursor.execute(f"grant {papel} to %s@%s", (usuario, host))
    cursor.execute(f"set default role {papel} to %s@%s", (usuario, host))
    return "senha trocada" if acao == "alter" else "criado"


if __name__ == "__main__":
    conexao = pymysql.connect(host="localhost", user="root", password=getpass("Senha do root do MySQL: "))
    cursor = conexao.cursor()
    # os usuarios novos entram do mesmo lugar que o root: usa o mesmo host da conta que aceitou o root
    cursor.execute("select current_user()")
    host = cursor.fetchone()[0].rsplit("@", 1)[1]
    for usuario, papel in usuarios.items():
        while True:
            senha = getpass(f"Senha nova para {usuario} (8 caracteres ou mais): ")
            if len(senha) < 8:
                print("A senha precisa ter 8 caracteres ou mais.")
            elif senha != getpass("Repita a senha: "):
                print("As senhas não conferem.")
            else:
                break
        try:
            print(f"{usuario}@{host}: {criar(cursor, usuario, papel, senha, host)} (perfil {papel})")
        except pymysql.MySQLError as erro:
            print(f"{usuario}@{host}: o MySQL recusou: {erro.args[-1]}")
    conexao.close()
