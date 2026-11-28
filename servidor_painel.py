import json
import os
import secrets
import subprocess
import sys
import threading
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler

# o painel.html aberto como arquivo so mostra dados; aberto por este servidor, o formulario de praga grava no banco
# uso: python servidor_painel.py  e abrir http://localhost:8000 no navegador (ctrl+c para parar)
pasta = os.path.dirname(os.path.abspath(__file__))
sync_lock = threading.Lock()
sync_state = {"status": "idle", "mensagem": "nenhuma coleta executada nesta sessao"}

def token_valido(handler):
    configurado = os.environ.get("SYNC_TOKEN", "")
    recebido = handler.headers.get("Authorization", "")
    return bool(configurado) and secrets.compare_digest(recebido, f"Bearer {configurado}")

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

    def do_GET(self):
        if self.path == "/health":
            self.responder(True, "online")
            return
        if self.path == "/sync/status":
            if not token_valido(self):
                self.send_error(401)
                return
            with sync_lock:
                estado = dict(sync_state)
            self.responder(True, estado["status"] + ": " + estado["mensagem"])
            return
        # so entrega o painel; o resto da pasta (scripts com a senha do banco) fica de fora
        if self.path.split("?")[0] in ("/", "/painel.html"):
            self.path = "/painel.html"
            super().do_GET()
        else:
            self.send_error(404)

    def do_HEAD(self):
        # o head (so o cabecalho) segue a mesma regra: sem isso, daria para saber se um script existe na pasta
        if self.path.split("?")[0] in ("/", "/painel.html"):
            self.path = "/painel.html"
            super().do_HEAD()
        else:
            self.send_error(404)

    def responder(self, ok, mensagem):
        corpo = json.dumps({"ok": ok, "mensagem": mensagem}, ensure_ascii=False).encode("utf-8")
        self.send_response(200 if ok else 400)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(corpo)))
        self.end_headers()
        self.wfile.write(corpo)

    def do_POST(self):
        if self.path == "/sync":
            if not token_valido(self):
                self.send_error(401)
                return
            with sync_lock:
                if sync_state["status"] == "running":
                    self.responder(False, "sincronizacao ja esta em andamento")
                    return
                sync_state.update(status="running", mensagem="coleta iniciada")
            threading.Thread(target=executar_sincronizacao, daemon=True).start()
            self.responder(True, "coleta iniciada")
            return
        if self.path != "/registrar":
            self.send_error(404)
            return
        try:
            tamanho = int(self.headers.get("Content-Length", 0))
            campos = json.loads(self.rfile.read(min(tamanho, 4096)))   # o formulario manda bem menos que 4 kb
        except (ValueError, TypeError):
            campos = None
        if not isinstance(campos, dict):
            self.responder(False, "pedido invalido")
            return
        # quem valida e grava e o registrar_praga.py (o mesmo do terminal), assim o insert fica num lugar so
        # o "--" separa as opcoes dos valores: uma nota que comece com "-" nao vira opcao
        resultado = subprocess.run(
            [sys.executable, "registrar_praga.py", "--estacao", str(campos.get("estacao", "HYD01")),
             "--praga", str(campos.get("praga", "Hypera postica")), "--fase", str(campos.get("fase", "larva")),
             "--", str(campos.get("data", "")), str(campos.get("quantidade", "")), str(campos.get("nota", ""))],
            capture_output=True, text=True, cwd=pasta,
        )
        # volta so a primeira linha de sucesso ou a mensagem de erro do registrar_praga.py: nunca o traceback
        if resultado.returncode == 0:
            self.responder(True, resultado.stdout.strip().splitlines()[0])
        else:
            erro = resultado.stderr.strip().splitlines()
            if not erro or "Traceback" in resultado.stderr:
                # erro inesperado: o detalhe aparece so nesta janela do servidor, nunca no navegador
                print(resultado.stderr, file=sys.stderr, flush=True)
                self.responder(False, "erro inesperado; veja a mensagem na janela do servidor_painel.py")
            else:
                self.responder(False, erro[-1])

# Local: HOST=127.0.0.1 e PORT=8000 por padrao. Em Render, HOST=0.0.0.0 e PORT vem do servico.
host = os.environ.get("HOST", "127.0.0.1")
porta = int(os.environ.get("PORT", "8000"))
print(f"painel em http://localhost:{porta} (ctrl+c para parar)", flush=True)
ThreadingHTTPServer((host, porta), Painel).serve_forever()
