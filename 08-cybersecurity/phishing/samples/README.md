# Phishing Samples (synthetic training data)

Four hand-written messages used by
[phishing-investigation-walkthrough.md](../phishing-investigation-walkthrough.md)
and by the Pester tests. They are **not real e-mails**:

- every domain is under `.example` (RFC 2606) – including the lookalikes
  `techc0rp.example` and `micros0ftonline.example`;
- every IP address is in a documentation range (RFC 5737: 192.0.2.0/24,
  198.51.100.0/24, 203.0.113.0/24);
- the attachment in `phish-003` is a harmless HTML placeholder sentence.

| File | Type | Expected verdict |
|---|---|---|
| `phish-001-password-expiry.eml` | Credential harvesting from a lookalike domain that passes SPF/DKIM/DMARC | Phishing (12) |
| `phish-002-ceo-payment-request.eml` | CEO fraud – display-name impersonation, reply-to elsewhere | Phishing (6) |
| `phish-003-remittance-attachment.eml` | Spoofed own domain, HTML-smuggling attachment, forged lower `Authentication-Results` | Phishing (10) |
| `legit-001-supplier-order.eml` | Real-looking supplier notification | NoIndicators (0) |
