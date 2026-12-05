"""App d'exemple du homelab : une page et une route de santé, bibliothèque standard seulement.

Simplification pour la prise en main : en cible, le code vit dans son propre dépôt (voir le README, étape 5).
Ce que la plateforme attend, et que cette app montre :
- écouter sur 0.0.0.0 et sur un port supérieur à 1024 (PORT, 8080 par défaut) ;
- répondre 200 sur une route de santé (/health) quand l'app est prête, avec sa version (« ok <tag> », lue par
  le test de fumée après déploiement) ;
- lire sa configuration dans les variables d'environnement, écrire ses journaux sur la sortie standard ;
- s'arrêter vite et proprement à SIGTERM (Kubernetes laisse 30 s au plus).
"""

import html
import os
import signal
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

VERSION = os.environ.get("APP_VERSION", "inconnue")  # fixée au build (Dockerfile, ARG APP_VERSION)
MESSAGE = os.environ.get("APP_MESSAGE", "Bonjour depuis le homelab")


def page(hote: str) -> bytes:
    """Page d'accueil : le nom d'hôte appelé dit l'environnement (<app>-dev = dev)."""
    return (
        "<!doctype html>\n"
        '<html lang="fr"><meta charset="utf-8"><title>Hello</title>\n'
        f"<h1>{html.escape(MESSAGE)}</h1>\n"
        f"<p>Version {html.escape(VERSION)}, servie pour {html.escape(hote)}.</p>\n"
        "</html>\n"
    ).encode()


class Gestionnaire(BaseHTTPRequestHandler):
    server_version = "hello"
    sys_version = ""

    def do_GET(self) -> None:  # noqa: N802 (nom imposé par http.server)
        if self.path == "/health":
            corps, type_ = f"ok {VERSION}\n".encode(), "text/plain; charset=utf-8"  # lu par le test de fumée
        elif self.path == "/":
            corps, type_ = page(self.headers.get("Host", "?")), "text/html; charset=utf-8"
        else:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Type", type_)
        self.send_header("Content-Length", str(len(corps)))
        self.end_headers()
        self.wfile.write(corps)

    def log_message(self, format: str, *args: object) -> None:  # noqa: A002
        # Journaux sur la sortie standard (lus dans Argo CD ou par kubectl logs), sans les sondes de santé.
        if self.path != "/health":
            print(f"{self.address_string()} {format % args}", flush=True)


def main() -> None:
    port = int(os.environ.get("PORT", "8080"))
    serveur = ThreadingHTTPServer(("0.0.0.0", port), Gestionnaire)  # noqa: S104 (écoute de tout le pod)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))  # arrêt immédiat et propre
    print(f"hello {VERSION} : écoute sur le port {port}", flush=True)
    serveur.serve_forever()


if __name__ == "__main__":
    main()
