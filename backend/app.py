import os
import boto3
from flask import Flask, request, jsonify, Response
from flask_cors import CORS
from botocore.exceptions import ClientError, NoCredentialsError
import logging

app = Flask(__name__)
CORS(app)
logging.basicConfig(level=logging.INFO)

# ── S3 client (reads from environment variables) ─────────────────────────────
def get_s3_client():
    return boto3.client(
        "s3",
        aws_access_key_id=os.environ["AWS_ACCESS_KEY_ID"],
        aws_secret_access_key=os.environ["AWS_SECRET_ACCESS_KEY"],
        region_name=os.environ.get("AWS_REGION", "us-east-1"),
    )

BUCKET = os.environ["S3_BUCKET_NAME"]


# ── Health check ─────────────────────────────────────────────────────────────
@app.route("/api/health")
def health():
    return jsonify({"status": "ok"})


# ── List all files in bucket ──────────────────────────────────────────────────
@app.route("/api/files", methods=["GET"])
def list_files():
    try:
        s3 = get_s3_client()
        response = s3.list_objects_v2(Bucket=BUCKET)
        files = []
        for obj in response.get("Contents", []):
            files.append({
                "key":           obj["Key"],
                "size":          obj["Size"],
                "last_modified": obj["LastModified"].isoformat(),
            })
        return jsonify({"files": files})
    except NoCredentialsError:
        return jsonify({"error": "AWS credentials not configured"}), 500
    except ClientError as e:
        return jsonify({"error": str(e)}), 500


# ── Upload a file ─────────────────────────────────────────────────────────────
@app.route("/api/upload", methods=["POST"])
def upload_file():
    if "file" not in request.files:
        return jsonify({"error": "No file provided"}), 400

    file = request.files["file"]
    if file.filename == "":
        return jsonify({"error": "Empty filename"}), 400

    try:
        s3 = get_s3_client()
        s3.upload_fileobj(
            file,
            BUCKET,
            file.filename,
            ExtraArgs={"ContentType": file.content_type or "application/octet-stream"},
        )
        app.logger.info(f"Uploaded: {file.filename}")
        return jsonify({"message": f"{file.filename} uploaded successfully", "key": file.filename})
    except ClientError as e:
        return jsonify({"error": str(e)}), 500


# ── Download a file ───────────────────────────────────────────────────────────
@app.route("/api/download/<path:key>", methods=["GET"])
def download_file(key):
    try:
        s3 = get_s3_client()
        s3_object = s3.get_object(Bucket=BUCKET, Key=key)
        content_type = s3_object["ContentType"]

        def generate():
            for chunk in s3_object["Body"].iter_chunks(chunk_size=8192):
                yield chunk

        return Response(
            generate(),
            headers={
                "Content-Disposition": f'attachment; filename="{key}"',
                "Content-Type": content_type,
            },
        )
    except ClientError as e:
        return jsonify({"error": str(e)}), 404


# ── Delete a file ─────────────────────────────────────────────────────────────
@app.route("/api/delete/<path:key>", methods=["DELETE"])
def delete_file(key):
    try:
        s3 = get_s3_client()
        s3.delete_object(Bucket=BUCKET, Key=key)
        app.logger.info(f"Deleted: {key}")
        return jsonify({"message": f"{key} deleted successfully"})
    except ClientError as e:
        return jsonify({"error": str(e)}), 500


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000, debug=False)
