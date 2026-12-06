"""Tests de l'app d'exemple : python -m unittest (dans app/), lancés par tests.yml sur chaque PR et par livrer avant le build."""

import threading
import unittest
import urllib.error
import urllib.request
from http.server import ThreadingHTTPServer

import main


class TestApp(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.serveur = ThreadingHTTPServer(("127.0.0.1", 0), main.Gestionnaire)
        cls.url = f"http://127.0.0.1:{cls.serveur.server_address[1]}"
        threading.Thread(target=cls.serveur.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls) -> None:
        cls.serveur.shutdown()

    def test_sante(self) -> None:
        with urllib.request.urlopen(f"{self.url}/health") as r:
            self.assertEqual((r.status, r.read()), (200, f"ok {main.VERSION}\n".encode()))

    def test_page(self) -> None:
        with urllib.request.urlopen(f"{self.url}/") as r:
            self.assertEqual(r.status, 200)
            self.assertIn("Bonjour depuis le homelab", r.read().decode())

    def test_inconnu(self) -> None:
        with self.assertRaises(urllib.error.HTTPError) as e:
            urllib.request.urlopen(f"{self.url}/absent")
        self.assertEqual(e.exception.code, 404)

    def test_echappement(self) -> None:
        self.assertNotIn(b"<script>", main.page("<script>"))


if __name__ == "__main__":
    unittest.main()
