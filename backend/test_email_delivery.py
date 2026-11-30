"""Unit tests for SoundBloom's production-only TLS SMTP delivery."""
from __future__ import annotations

import os
import unittest
from unittest.mock import patch

from email_delivery import EmailDeliveryError, ensure_delivery_configured, send_account_token_email


SMTP_ENV = {
    "SOUNDBLOOM_SMTP_HOST": "smtp.example.test",
    "SOUNDBLOOM_SMTP_PORT": "465",
    "SOUNDBLOOM_SMTP_USERNAME": "mailer@example.test",
    "SOUNDBLOOM_SMTP_PASSWORD": "unit-test-password",
    "SOUNDBLOOM_SMTP_FROM": "SoundBloom <noreply@example.test>",
    "SOUNDBLOOM_SMTP_TLS_MODE": "ssl",
}


class EmailDeliveryTests(unittest.TestCase):
    def test_missing_smtp_config_fails_closed(self) -> None:
        with patch.dict(os.environ, {}, clear=True):
            with self.assertRaises(EmailDeliveryError):
                ensure_delivery_configured()

    def test_smtp_ssl_sends_one_time_code_securely(self) -> None:
        with patch.dict(os.environ, SMTP_ENV, clear=True):
            with patch("email_delivery.smtplib.SMTP_SSL") as smtp_factory:
                token = "A" * 32
                send_account_token_email("listener@example.test", token, purpose="verify")
                smtp_factory.assert_called_once()
                smtp = smtp_factory.return_value.__enter__.return_value
                smtp.login.assert_called_once_with("mailer@example.test", "unit-test-password")
                mail = smtp.send_message.call_args.args[0]
                self.assertEqual(mail["To"], "listener@example.test")
                self.assertIn("Verify", mail["Subject"])
                self.assertIn(token, mail.get_content())

    def test_starttls_is_required_before_login(self) -> None:
        env = {**SMTP_ENV, "SOUNDBLOOM_SMTP_TLS_MODE": "starttls", "SOUNDBLOOM_SMTP_PORT": "587"}
        with patch.dict(os.environ, env, clear=True):
            with patch("email_delivery.smtplib.SMTP") as smtp_factory:
                send_account_token_email("listener@example.test", "B" * 32, purpose="reset")
                smtp = smtp_factory.return_value.__enter__.return_value
                smtp.starttls.assert_called_once()
                smtp.login.assert_called_once()
                smtp.send_message.assert_called_once()
                self.assertLess(
                    [c[0] for c in smtp.mock_calls].index("starttls"),
                    [c[0] for c in smtp.mock_calls].index("login"),
                )

    def test_bad_recipient_and_token_rejected(self) -> None:
        with patch.dict(os.environ, SMTP_ENV, clear=True):
            with self.assertRaises(EmailDeliveryError):
                send_account_token_email("test@example.test\r\nBcc: victim@example.test", "C" * 32, purpose="verify")
            with self.assertRaises(EmailDeliveryError):
                send_account_token_email("listener@example.test", "short", purpose="reset")

    def test_smtp_errors_do_not_expose_provider_details(self) -> None:
        with patch.dict(os.environ, SMTP_ENV, clear=True):
            with patch("email_delivery.smtplib.SMTP_SSL", side_effect=OSError("secret-server-data")):
                with self.assertRaisesRegex(EmailDeliveryError, "^SMTP delivery failed$"):
                    send_account_token_email("listener@example.test", "D" * 32, purpose="verify")


if __name__ == "__main__":
    unittest.main()
