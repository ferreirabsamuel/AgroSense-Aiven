import json
import os
import secrets
import subprocess
import sys
import threading
import time
from http.cookies import SimpleCookie
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler
from urllib.parse import urlsplit

from auth import autenticar

# O painel e servido pelo servidor para manter os arquivos e scripts do projeto privados.
# O login e a sessao sao validados aqui; abrir painel.html diretamente nao autentica.
pasta = os.path.dirname(os.path.abspath(__file__))
COOKIE_SESSAO = "agrosense_session"
DURACAO_SESSAO = 8 * 60 * 60
sessoes = {}
sessao_lock = threading.Lock()
sync_lock = threading.Lock()
sync_state = {"status": "idle", "mensagem": "nenhuma coleta executada nesta sessao"}


def token_valido(handler):
    configurado = os.environ.get("SYNC_TOKEN", "")
    recebido = handler.headers.get("Authorization", "")
    return bool(configurado) and secrets.compare_digest(recebido, f"Bearer {configurado}")


def token_sessao(handler):
    cookie = SimpleCookie()
    try:
        cookie.load(handler.headers.get("Cookie", ""))
    except Exception:
        return None
    valor = cookie.get(COOKIE_SESSAO)
    return valor.value if valor else None


def sessao_atual(handler):
    token = token_sessao(handler)
    if not token:
        return None
    agora = time.time()
    with sessao_lock:
        sessao = sessoes.get(token)
        if not sessao:
            return None
        if sessao["expira"] <= agora:
            sessoes.pop(token, None)
            return None
        return dict(sessao["usuario"])


def cookie_sessao(token, handler, duracao=DURACAO_SESSAO):
    partes = [f"{COOKIE_SESSAO}={token}", "Path=/", "HttpOnly", "SameSite=Strict", f"Max-Age={duracao}"]
    if os.environ.get("RENDER_EXTERNAL_URL", "").startswith("https://") or handler.headers.get("X-Forwarded-Proto") == "https":
        partes.append("Secure")
    return "; ".join(partes)


def executar_sincronizacao():
    try:
        print("Iniciando sincronizacao agendada", flush=True)
        resultado = subprocess.run(
            [sys.executable, "sincronizar_clima.py"], cwd=pasta,
            capture_output=True, text=True, timeout=12 * 60,
        )
        if resultado.stdout:
            print(resultado.stdout, end="", flush=True)
        if resultado.returncode == 0:
            with sync_lock:
                sync_state.update(status="success", mensagem="sincronizacao concluida")
        else:
            if resultado.stderr:
                print(resultado.stderr, file=sys.stderr, flush=True)
            with sync_lock:
                sync_state.update(status="failed", mensagem="a coleta terminou com erro; consulte os logs do Render")
    except subprocess.TimeoutExpired:
        with sync_lock:
            sync_state.update(status="failed", mensagem="a coleta excedeu o limite de 12 minutos")
    except Exception as erro:
        print(f"Erro na sincronizacao: {erro}", file=sys.stderr, flush=True)
        with sync_lock:
            sync_state.update(status="failed", mensagem="erro inesperado; consulte os logs do Render")


class Painel(SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=pasta, **kwargs)

    def responder_json(self, dados, status=200, cabecalhos=(), enviar_corpo=True):
        corpo = json.dumps(dados, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(corpo)))
        self.send_header("Cache-Control", "no-store")
        for nome, valor in cabecalhos:
            self.send_header(nome, valor)
        self.end_headers()
        if enviar_corpo:
            self.wfile.write(corpo)

    def responder(self, ok, mensagem, status=200):
        self.responder_json({"ok": ok, "mensagem": mensagem}, status=status)

    def redirecionar(self, destino, enviar_corpo=True):
        self.send_response(303)
        self.send_header("Location", destino)
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", "0")
        self.end_headers()

    def servir_html(self, nome, enviar_corpo=True):
        caminho = os.path.join(pasta, nome)
        try:
            with open(caminho, "rb") as arquivo:
                corpo = arquivo.read()
        except OSError:
            self.send_error(503, "Pagina temporariamente indisponivel")
            return
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(corpo)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        if enviar_corpo:
            self.wfile.write(corpo)

    def do_GET(self):
        caminho = urlsplit(self.path).path
        usuario = sessao_atual(self)

        if caminho == "/health":
            self.responder(True, "online")
            return
        if caminho == "/sync/status":
            if not token_valido(self):
                self.send_error(401)
                return
            with sync_lock:
                estado = dict(sync_state)
            self.responder(True, estado["status"] + ": " + estado["mensagem"])
            return
        if caminho == "/session":
            if not usuario:
                self.responder(False, "sessao expirada", status=401)
                return
            self.responder_json({"nome": usuario["nome"], "perfil": usuario["perfil"]})
            return
        if caminho == "/":
            self.redirecionar("/talhoes" if usuario else "/login", enviar_corpo=False)
            return
        if caminho == "/login":
            if usuario:
                self.redirecionar("/talhoes", enviar_corpo=False)
            else:
                self.servir_html("login.html")
            return
        if caminho == "/talhoes":
            if not usuario:
                self.redirecionar("/login", enviar_corpo=False)
            else:
                self.servir_html("talhoes.html")
            return
        if caminho == "/painel.html":
            if not usuario:
                self.redirecionar("/login", enviar_corpo=False)
            else:
                self.servir_html("painel.html")
            return
        self.send_error(404)

    def do_HEAD(self):
        caminho = urlsplit(self.path).path
        usuario = sessao_atual(self)
        if caminho == "/health":
            self.responder_json({"ok": True, "mensagem": "online"}, enviar_corpo=False)
        elif caminho == "/":
            self.redirecionar("/talhoes" if usuario else "/login", enviar_corpo=False)
        elif caminho == "/login":
            if usuario:
                self.redirecionar("/talhoes", enviar_corpo=False)
            else:
                self.servir_html("login.html", enviar_corpo=False)
        elif caminho == "/talhoes":
            if usuario:
                self.servir_html("talhoes.html", enviar_corpo=False)
            else:
                self.redirecionar("/login", enviar_corpo=False)
        elif caminho == "/painel.html":
            if usuario:
                self.servir_html("painel.html", enviar_corpo=False)
            else:
                self.redirecionar("/login", enviar_corpo=False)
        else:
            self.send_error(404)

    def do_POST(self):
        caminho = urlsplit(self.path).path

        if caminho == "/sync":
            if not token_valido(self):
                self.send_error(401)
                return
            with sync_lock:
                if sync_state["status"] == "running":
                    self.responder(False, "sincronizacao ja esta em andamento", status=409)
                    return
                sync_state.update(status="running", mensagem="coleta iniciada")
            threading.Thread(target=executar_sincronizacao, daemon=True).start()
            self.responder(True, "coleta iniciada")
            return

        if caminho == "/login":
            try:
                tamanho = int(self.headers.get("Content-Length", "0"))
                if tamanho < 0 or tamanho > 4096:
                    raise ValueError("pedido muito grande")
                campos = json.loads(self.rfile.read(tamanho))
            except (ValueError, TypeError, json.JSONDecodeError):
                campos = None
            if not isinstance(campos, dict):
                self.responder(False, "pedido de login invalido", status=400)
                return

            email = campos.get("email")
            senha = campos.get("senha")
            if not isinstance(email, str) or not isinstance(senha, str) or len(email) > 255 or len(senha) > 256:
                self.responder(False, "E-mail ou senha incorretos.", status=401)
                return
            try:
                usuario = autenticar(email, senha)
            except Exception as erro:
                print(f"Falha no servico de autenticacao: {type(erro).__name__}", file=sys.stderr, flush=True)
                self.responder(False, "Nao foi possivel verificar o login agora. Tente novamente.", status=503)
                return
            if not usuario:
                self.responder(False, "E-mail ou senha incorretos.", status=401)
                return

            token = secrets.token_urlsafe(32)
            dados_usuario = {"id": usuario["id"], "nome": usuario["nome"], "perfil": usuario["perfil"]}
            with sessao_lock:
                agora = time.time()
                expiradas = [chave for chave, valor in sessoes.items() if valor["expira"] <= agora]
                for chave in expiradas:
                    sessoes.pop(chave, None)
                sessoes[token] = {"usuario": dados_usuario, "expira": time.time() + DURACAO_SESSAO}
            self.responder_json(
                {"ok": True, "mensagem": "Login realizado."},
                cabecalhos=(("Set-Cookie", cookie_sessao(token, self)),),
            )
            return

        if caminho == "/logout":
            token = token_sessao(self)
            if token:
                with sessao_lock:
                    sessoes.pop(token, None)
            self.responder_json(
                {"ok": True, "mensagem": "Sessao encerrada."},
                cabecalhos=(("Set-Cookie", cookie_sessao("", self, duracao=0)),),
            )
            return

        if caminho != "/registrar":
            self.send_error(404)
            return

        usuario = sessao_atual(self)
        if not usuario:
            self.responder(False, "Sua sessao expirou. Entre novamente.", status=401)
            return
        if usuario["perfil"] not in ("administrador", "tecnico"):
            self.responder(False, "Seu perfil permite consultar, mas nao registrar visitas.", status=403)
            return

        try:
            tamanho = int(self.headers.get("Content-Length", 0))
            campos = json.loads(self.rfile.read(min(tamanho, 4096)))
        except (ValueError, TypeError, json.JSONDecodeError):
            campos = None
        if not isinstance(campos, dict):
            self.responder(False, "pedido invalido", status=400)
            return
        # Quem valida e grava e registrar_praga.py; os argumentos continuam sem acesso ao shell.
        resultado = subprocess.run(
            [sys.executable, "registrar_praga.py", "--estacao", str(campos.get("estacao", "HYD01")),
             "--praga", str(campos.get("praga", "Hypera postica")), "--fase", str(campos.get("fase", "larva")),
             "--", str(campos.get("data", "")), str(campos.get("quantidade", "")), str(campos.get("nota", ""))],
            capture_output=True, text=True, cwd=pasta,
        )
        if resultado.returncode == 0:
            self.responder(True, resultado.stdout.strip().splitlines()[0])
        else:
            erro = resultado.stderr.strip().splitlines()
            if not erro or "Traceback" in resultado.stderr:
                print(resultado.stderr, file=sys.stderr, flush=True)
                self.responder(False, "erro inesperado; veja a mensagem nos logs do servidor_painel.py", status=500)
            else:
                self.responder(False, erro[-1], status=400)


# Local: HOST=127.0.0.1 e PORT=8000 por padrao. Em Render, HOST=0.0.0.0 e PORT vem do servico.
host = os.environ.get("HOST", "127.0.0.1")
porta = int(os.environ.get("PORT", "8000"))
print(f"painel em http://localhost:{porta} (ctrl+c para parar)", flush=True)
ThreadingHTTPServer((host, porta), Painel).serve_forever()
