"""Password policy checker, used by /api/admin/check-password and the CI password gate.

Variant dv-aibol-amantai-8254: minimum length 16, symbol NOT required.
The same policy is enforced inside MySQL by the validate_password component
(length=16, mixed_case_count=1, number_count=1, special_char_count=0).
"""

import string

DEFAULT_MIN_LENGTH = 16
DEFAULT_REQUIRE_SYMBOL = False

# fmt: off
COMMON_PASSWORDS = {
    "password", "password1", "password123", "123456", "12345678", "123456789",
    "qwerty", "qwerty123", "admin", "admin123", "letmein", "welcome", "welcome1",
    "iloveyou", "monkey", "dragon", "football", "abc123", "111111", "postgres",
    "mysql", "root", "changeme", "secret", "passw0rd", "p@ssw0rd", "narxoz",
    "passwordpassword", "password12345678", "qwertyuiopasdfgh", "1234567890123456",
}
# fmt: on


def check_password(
    password: str,
    min_length: int = DEFAULT_MIN_LENGTH,
    require_symbol: bool = DEFAULT_REQUIRE_SYMBOL,
) -> dict:
    rules = {
        "min_length": len(password) >= min_length,
        "has_upper": any(c.isupper() for c in password),
        "has_lower": any(c.islower() for c in password),
        # keep: MySQL validate_password number_count=1 requires a digit too
        "has_digit": any(c.isdigit() for c in password),
        "not_common": password.lower() not in COMMON_PASSWORDS,
    }
    has_symbol = any(c in string.punctuation for c in password)
    if require_symbol:
        rules["has_symbol"] = has_symbol
    return {
        "ok": all(rules.values()),
        "min_length": min_length,
        "require_symbol": require_symbol,
        "has_symbol": has_symbol,
        "rules": rules,
    }
