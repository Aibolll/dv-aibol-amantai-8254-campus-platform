"""Download a MySQL dump from S3 for the restore test (pod dv-aibol-amantai-8254-restore-test).

RESTORE_KEY = "latest" (newest object under mysql/<db>/) or a full object key.
Verifies the SHA-256 stored at upload time; writes /restore/dump.sql.gz and /restore/meta.env.
Also creates a random root password for the TEMPORARY MySQL in /run/temp-root/password
(memory-backed volume, mode 0640, never printed). Exit code 1 on any failure.
"""

import hashlib
import os
import secrets
import sys

import boto3

BUCKET = os.environ["BUCKET"]
DB = os.environ.get("DB_NAME", "career_fair")


def main() -> int:
    s3 = boto3.client("s3")
    key = os.environ.get("RESTORE_KEY", "latest")
    if key == "latest":
        keys = []
        for page in s3.get_paginator("list_objects_v2").paginate(Bucket=BUCKET, Prefix=f"mysql/{DB}/"):
            keys += [o["Key"] for o in page.get("Contents", []) if o["Key"].endswith(".sql.gz")]
        if not keys:
            print(f"ERROR: no backups under s3://{BUCKET}/mysql/{DB}/", file=sys.stderr)
            return 1
        key = max(keys)  # keys end with a UTC timestamp, so the max is the newest
    obj = s3.get_object(Bucket=BUCKET, Key=key)
    data = obj["Body"].read()
    want = obj["Metadata"].get("sha256", "")
    got = hashlib.sha256(data).hexdigest()
    if got != want:
        print(f"ERROR: checksum mismatch for {key}: got {got}, stored {want}", file=sys.stderr)
        return 1
    open("/restore/dump.sql.gz", "wb").write(data)
    with open("/restore/meta.env", "w", encoding="utf-8") as f:
        f.write(f"key={key}\nsha256={got}\nrows_booths={obj['Metadata'].get('rows-booths', '?')}\n")
    fd = os.open("/run/temp-root/password", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o640)
    os.write(fd, secrets.token_urlsafe(24).encode())
    os.close(fd)
    print(f"fetched s3://{BUCKET}/{key} ({len(data)} bytes), sha256 verified: {got}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
