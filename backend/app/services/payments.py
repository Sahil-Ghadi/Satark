"""UPI data preview, never a recipient-verification or payment-authorisation service."""
import re
from decimal import Decimal, InvalidOperation
from urllib.parse import urlsplit, parse_qs


def inspect_payment(raw):
    try:
        uri = urlsplit(raw.strip())
        if uri.scheme.lower() != "upi" or uri.netloc.lower() != "pay" or uri.path not in ("", "/"):
            raise ValueError("A upi://pay link is required.")
        values = parse_qs(uri.query, keep_blank_values=True, max_num_fields=30)
        if any(len(values.get(key, [])) > 1 for key in ("pa", "pn", "am", "cu", "tn")):
            raise ValueError("Ambiguous duplicate payment parameters.")
        data = {key: value[0] for key, value in values.items()}
        payee = data.get("pa", "")
        if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]{1,255}@[A-Za-z][A-Za-z0-9.-]{1,63}", payee):
            raise ValueError("A valid recipient UPI ID is required.")
        amount = None
        if "am" in data:
            if not re.fullmatch(r"\d+(?:\.\d{1,2})?", data["am"]):
                raise ValueError("Invalid payment amount.")
            number = Decimal(data["am"])
            if not number.is_finite() or not 0 < number <= 10000000:
                raise ValueError("Invalid payment amount.")
            amount = str(number.quantize(Decimal("0.01")))
        if data.get("cu", "INR").upper() != "INR":
            raise ValueError("Only INR previews are supported.")
        label = f"{data.get('pn', '')} {data.get('tn', '')}"
        lure = bool(re.search(r"receive|refund|cashback|reward|prize|claim|कैशबैक|इनाम|बक्षीस|परतावा|पैसे मिळवा", label, re.I))
        return {"payee":payee,"display_name":data.get("pn", payee),"amount":amount,
                "currency":"INR","receive_lure":lure,"recipient_verified":False,
                "payment_enforced":False,"risk_level":"dangerous" if lure else "suspicious" if amount and Decimal(amount)>=10000 else "no_red_flags"}
    except (InvalidOperation, ValueError) as error:
        raise ValueError(str(error) or "Invalid payment link.") from None
