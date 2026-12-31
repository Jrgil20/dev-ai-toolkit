"""Each test attacks one property of run_untrusted."""

import os
import threading
import time
import unittest

from run_untrusted import run_untrusted


class RunUntrustedTest(unittest.TestCase):
    def test_ok(self):
        self.assertEqual(run_untrusted("print(2 + 2)").stdout, "4\n")

    def test_error_names_the_exception(self):
        r = run_untrusted("1 / 0")
        self.assertEqual(r.outcome, "error")
        self.assertIn("ZeroDivisionError", r.error)

    def test_timeout_works_outside_the_main_thread(self):
        got = []
        start = time.monotonic()
        t = threading.Thread(target=lambda: got.append(run_untrusted("while True: pass", timeout=0.5)))
        t.start()
        t.join(5)
        self.assertEqual([r.outcome for r in got], ["timeout"])
        self.assertLess(time.monotonic() - start, 3)

    def test_memory_limit(self):
        self.assertIn("MemoryError", run_untrusted("x = bytearray(1024**3)").error)

    def test_environment_has_no_secrets(self):
        os.environ["API_KEY_TEST"] = "secret"
        self.addCleanup(os.environ.pop, "API_KEY_TEST")
        r = run_untrusted("import os; print(os.environ.get('API_KEY_TEST'))")
        self.assertEqual(r.stdout, "None\n")


if __name__ == "__main__":
    unittest.main()
