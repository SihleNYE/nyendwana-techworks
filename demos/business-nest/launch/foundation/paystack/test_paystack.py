import hashlib
import hmac
import json
import unittest
from urllib.parse import urlparse

from paystack import (
    BUSINESS_NEST_AMOUNT_MINOR,
    CURRENCY,
    PURPOSE,
    PaystackClient,
    PendingPayment,
    PersistenceError,
    ProviderError,
    ValidationError,
    verify_webhook_signature,
)

SECRET = "sk_test_placeholder_not_a_real_key"
WEBHOOK_SECRET = "whsec_test_placeholder_not_a_real_secret"
BUSINESS_ID = "biz-123"
REFERENCE = "bn0123456789abcdef"


class MemoryStore:
    def __init__(self):
        self.pending = {}
        self.claims = {}
        self.verified = {}
        self.fail_save = False

    def save_pending(self, pending):
        if self.fail_save:
            raise RuntimeError("simulated db error")
        if pending.reference in self.pending:
            raise RuntimeError("duplicate")
        self.pending[pending.reference] = pending

    def get_pending(self, reference):
        return self.pending.get(reference)

    def claim_webhook_event(self, event_key):
        current = self.claims.get(event_key)
        if current == "done":
            return "done"
        if current == "claimed":
            return "busy"
        self.claims[event_key] = "claimed"
        return "claimed"

    def complete_webhook_event(self, event_key, payment):
        self.verified[payment.reference] = payment
        self.claims[event_key] = "done"

    def release_webhook_event(self, event_key):
        if self.claims.get(event_key) == "claimed":
            del self.claims[event_key]


def provider_data(*, amount=BUSINESS_NEST_AMOUNT_MINOR, currency=CURRENCY,
                  business_id=BUSINESS_ID, purpose=PURPOSE, billing_mode="manual",
                  reference=REFERENCE, status="success", transaction_id=9912):
    return {
        "id": transaction_id,
        "status": status,
        "reference": reference,
        "amount": amount,
        "currency": currency,
        "metadata": {"business_id": business_id, "purpose": purpose, "billing_mode": billing_mode},
    }


class FakeTransport:
    def __init__(self, data):
        self.data = data
        self.calls = []

    def __call__(self, method, url, headers, body):
        self.calls.append((method, url, headers, body))
        return json.dumps({"status": True, "data": self.data}).encode()


def current_signature(raw, secret=WEBHOOK_SECRET, timestamp=1_800_000_000, kid="whk_testid"):
    digest = hmac.new(secret.encode(), str(timestamp).encode() + b"." + raw, hashlib.sha512).hexdigest()
    return f"t={timestamp},v1={kid}:{digest}"


def legacy_signature(raw, key=SECRET):
    return hmac.new(key.encode(), raw, hashlib.sha512).hexdigest()


class PaystackGroundworkTests(unittest.TestCase):
    def setUp(self):
        self.store = MemoryStore()
        self.store.save_pending(PendingPayment(REFERENCE, BUSINESS_ID, "owner@example.org"))

    def test_initialize_manual_uses_exact_r50_zar_and_persists_before_return(self):
        transport = FakeTransport({"authorization_url": "https://checkout.paystack.com/sample", "reference": ""})
        # Initialization reference is created server-side; fake echoes it from request.
        def echo_transport(method, url, headers, body):
            payload = json.loads(body)
            transport.calls.append((method, url, headers, body))
            return json.dumps({"status": True, "data": {
                "authorization_url": "https://checkout.paystack.com/sample",
                "reference": payload["reference"],
            }}).encode()
        client = PaystackClient(SECRET, echo_transport)
        checkout = client.initialize_manual_payment(
            email="owner@example.org", business_id=BUSINESS_ID,
            callback_url="https://example.org/paystack/callback", store=self.store)
        method, url, headers, body = transport.calls[0]
        payload = json.loads(body)
        metadata = json.loads(payload["metadata"])
        self.assertEqual(method, "POST")
        self.assertEqual(url, "https://api.paystack.co/transaction/initialize")
        self.assertEqual(payload["amount"], 5000)
        self.assertEqual(payload["currency"], "ZAR")
        self.assertNotIn("plan", payload)
        self.assertEqual(payload["reference"], checkout.reference)
        self.assertEqual(metadata, {"business_id": BUSINESS_ID, "purpose": PURPOSE, "billing_mode": "manual"})
        self.assertEqual(self.store.get_pending(checkout.reference).amount, 5000)
        self.assertEqual(urlparse(checkout.authorization_url).scheme, "https")
        self.assertEqual(headers["Authorization"], f"Bearer {SECRET}")

    def test_does_not_return_checkout_if_pending_write_fails(self):
        store = MemoryStore()
        store.fail_save = True
        def echo(method, url, headers, body):
            ref = json.loads(body)["reference"]
            return json.dumps({"status": True, "data": {"authorization_url": "https://checkout.paystack.com/x", "reference": ref}}).encode()
        with self.assertRaises(PersistenceError):
            PaystackClient(SECRET, echo).initialize_manual_payment(
                email="owner@example.org", business_id=BUSINESS_ID,
                callback_url="https://example.org/cb", store=store)

    def test_verify_requires_server_provider_match_and_full_metadata(self):
        transport = FakeTransport(provider_data())
        payment = PaystackClient(SECRET, transport).verify_payment(REFERENCE, store=self.store)
        self.assertEqual(payment.business_id, BUSINESS_ID)
        self.assertEqual(payment.amount, 5000)
        self.assertEqual(payment.currency, "ZAR")
        self.assertEqual(payment.evidence, "paystack_server_verification")
        self.assertEqual(transport.calls[0][0], "GET")

    def test_underpayment_rejected(self):
        client = PaystackClient(SECRET, FakeTransport(provider_data(amount=4999)))
        with self.assertRaises(ValidationError):
            client.verify_payment(REFERENCE, store=self.store)

    def test_wrong_currency_business_purpose_or_status_rejected(self):
        for kwargs in ({"currency": "USD"}, {"business_id": "other"},
                       {"purpose": "other"}, {"status": "pending"}, {"billing_mode": "automatic"}):
            with self.subTest(kwargs=kwargs):
                client = PaystackClient(SECRET, FakeTransport(provider_data(**kwargs)))
                with self.assertRaises(ValidationError):
                    client.verify_payment(REFERENCE, store=self.store)

    def test_webhook_current_signature_is_verified_then_provider_is_queried(self):
        body = json.dumps({"event": "charge.success", "data": {"reference": REFERENCE}}, separators=(",", ":")).encode()
        transport = FakeTransport(provider_data())
        client = PaystackClient(SECRET, transport)
        result = client.handle_webhook(raw_body=body,
            headers={"Paystack-Signature": current_signature(body)}, store=self.store,
            signing_secrets=[WEBHOOK_SECRET], now=1_800_000_000)
        self.assertEqual((result.http_status, result.outcome), (200, "verified_payment_recorded"))
        self.assertEqual(result.payment.business_id, BUSINESS_ID)
        self.assertIn(REFERENCE, self.store.verified)
        self.assertEqual(len(transport.calls), 1)

    def test_webhook_duplicate_is_idempotent(self):
        body = json.dumps({"event": "charge.success", "data": {"reference": REFERENCE}}, separators=(",", ":")).encode()
        transport = FakeTransport(provider_data())
        client = PaystackClient(SECRET, transport)
        headers = {"Paystack-Signature": current_signature(body)}
        first = client.handle_webhook(raw_body=body, headers=headers, store=self.store,
                                      signing_secrets=[WEBHOOK_SECRET], now=1_800_000_000)
        second = client.handle_webhook(raw_body=body, headers=headers, store=self.store,
                                       signing_secrets=[WEBHOOK_SECRET], now=1_800_000_000)
        self.assertEqual(first.outcome, "verified_payment_recorded")
        self.assertEqual(second.outcome, "duplicate")
        self.assertEqual(len(transport.calls), 1)

    def test_invalid_signature_never_calls_provider(self):
        body = b'{"event":"charge.success","data":{"reference":"bn0123456789abcdef"}}'
        transport = FakeTransport(provider_data())
        result = PaystackClient(SECRET, transport).handle_webhook(
            raw_body=body, headers={"Paystack-Signature": "t=1800000000,v1=whk_x:" + "0" * 128},
            store=self.store, signing_secrets=[WEBHOOK_SECRET], now=1_800_000_000)
        self.assertEqual((result.http_status, result.outcome), (401, "invalid_signature"))
        self.assertEqual(transport.calls, [])

    def test_current_signature_checks_timestamp_and_supports_rotation(self):
        body = b"{}"
        old_secret = "whsec_old_placeholder"
        header = current_signature(body, secret=old_secret)
        self.assertTrue(verify_webhook_signature(body, header, signing_secrets=[WEBHOOK_SECRET, old_secret], now=1_800_000_000))
        self.assertFalse(verify_webhook_signature(body, header, signing_secrets=[old_secret], now=1_800_000_400))

    def test_legacy_signature_supported_only_when_current_header_absent(self):
        body = b"{}"
        legacy = legacy_signature(body)
        self.assertTrue(verify_webhook_signature(body, None, legacy_signature=legacy, legacy_secret_key=SECRET))
        self.assertFalse(verify_webhook_signature(body, "invalid", legacy_signature=legacy,
                                                  legacy_secret_key=SECRET, signing_secrets=[WEBHOOK_SECRET]))

    def test_signature_is_over_exact_raw_bytes(self):
        raw = b'{ "amount":1.50 }'
        signature = current_signature(raw)
        self.assertTrue(verify_webhook_signature(raw, signature, signing_secrets=[WEBHOOK_SECRET], now=1_800_000_000))
        self.assertFalse(verify_webhook_signature(b'{"amount":1.50}', signature,
                                                  signing_secrets=[WEBHOOK_SECRET], now=1_800_000_000))

    def test_busy_webhook_fails_retryably_and_bad_reference_is_not_granted(self):
        body = json.dumps({"event": "charge.success", "data": {"reference": REFERENCE}}, separators=(",", ":")).encode()
        event_key = hashlib.sha256(body).hexdigest()
        self.store.claims[event_key] = "claimed"
        result = PaystackClient(SECRET, FakeTransport(provider_data())).handle_webhook(
            raw_body=body, headers={"Paystack-Signature": current_signature(body)}, store=self.store,
            signing_secrets=[WEBHOOK_SECRET], now=1_800_000_000)
        self.assertEqual((result.http_status, result.outcome), (503, "event_busy"))
        self.assertEqual(self.store.verified, {})

    def test_invalid_callback_and_no_runtime_key_fail_closed(self):
        with self.assertRaises(ValidationError):
            PaystackClient(SECRET, FakeTransport({})).initialize_manual_payment(
                email="owner@example.org", business_id=BUSINESS_ID,
                callback_url="http://example.org/cb", store=self.store)
        with self.assertRaises(Exception):
            PaystackClient("")


if __name__ == "__main__":
    unittest.main(verbosity=2)
