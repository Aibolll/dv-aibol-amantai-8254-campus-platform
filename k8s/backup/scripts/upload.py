"""Upload a MySQL dump to S3 (dv-aibol-amantai-8254 backup CronJob, container "upload").

Reads /work/dump.sql.gz and /work/meta.env written by the "dump" init container.
Credentials: boto3 default chain -> instance profile of the node via IMDSv2 (no keys).
Key: mysql/<db>/YYYY/MM/DD/dv-aibol-amantai-8254-<db>-YYYYMMDDTHHMMSSZ.sql.gz
S3 stores a SHA-256 checksum (ChecksumAlgorithm) and the hex digest + row count as metadata.
Exit code 1 on any failure.
"""

import datetime
import hashlib
import os
import sys

import boto3

BUCKET = os.environ["BUCKET"]
DB = os.environ.get("DB_NAME", "career_fair")
PREFIX = os.environ.get("PREFIX", "dv-aibol-amantai-8254")


def main() -> int:
    path = "/work/dump.sql.gz"
    meta = dict(line.strip().split("=", 1) for line in open("/work/meta.env", encoding="utf-8") if "=" in line)
    data = open(path, "rb").read()
    if len(data) < 100:
        print(f"ERROR: dump too small ({len(data)} bytes)", file=sys.stderr)
        return 1
    now = datetime.datetime.now(datetime.UTC)
    key = f"mysql/{DB}/{now:%Y/%m/%d}/{PREFIX}-{DB}-{now:%Y%m%dT%H%M%SZ}.sql.gz"
    sha = hashlib.sha256(data).hexdigest()
    boto3.client("s3").put_object(
        Bucket=BUCKET,
        Key=key,
        Body=data,
        ContentType="application/gzip",
        ChecksumAlgorithm="SHA256",
        Metadata={
            "sha256": sha,
            "rows-booths": meta.get("rows_booths", "?"),
            "mysql-version": meta.get("version", "?"),
        },
    )
    print(f"uploaded s3://{BUCKET}/{key}")
    print(f"size={len(data)} bytes sha256={sha} rows_booths={meta.get('rows_booths')} mysql={meta.get('version')}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
