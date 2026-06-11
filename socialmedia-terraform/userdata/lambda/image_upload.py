import json
import base64
import uuid
import os
from datetime import datetime
import boto3

s3 = boto3.client('s3')
BUCKET_NAME = os.environ.get('S3_BUCKET_NAME')
MAX_SIZE = 5 * 1024 * 1024
ALLOWED_EXTENSIONS = ['jpeg', 'jpg', 'png', 'gif', 'webp']

def handler(event, context):
    try:
        # Handle preflight CORS
        if event.get('requestContext', {}).get('http', {}).get('method') == 'OPTIONS':
            return cors_response(200, {})

        http_method = event.get('requestContext', {}).get('http', {}).get('method', '')
        headers = event.get('headers', {}) or {}

        if http_method == 'POST':
            return upload_image(event, headers)
        elif http_method == 'GET':
            return get_image(event)
        else:
            return cors_response(405, {'error': 'Method not allowed'})

    except Exception as e:
        print(f"Error: {str(e)}")
        return cors_response(500, {'error': 'Internal server error'})


def upload_image(event, headers):
    try:
        # Get content type header (case-insensitive)
        content_type = headers.get('Content-Type') or headers.get('content-type') or 'image/jpeg'
        
        # Handle multipart form data
        body = event.get('body', '')
        is_base64 = event.get('isBase64Encoded', False)
        
        if is_base64:
            file_content = base64.b64decode(body)
        else:
            file_content = body.encode() if isinstance(body, str) else body

        # Validate file size
        if len(file_content) > MAX_SIZE:
            return cors_response(400, {'error': 'File too large. Max 5MB allowed'})

        # Get file extension from content type
        ext = content_type.split('/')[-1].split(';')[0]
        if ext not in ALLOWED_EXTENSIONS:
            return cors_response(400, {'error': f'File type not allowed. Allowed: {ALLOWED_EXTENSIONS}'})

        # Generate unique filename
        file_name = f"uploads/{datetime.now().strftime('%Y/%m/%d')}/{uuid.uuid4()}.{ext}"

        # Upload to S3
        s3.put_object(
            Bucket=BUCKET_NAME,
            Key=file_name,
            Body=file_content,
            ContentType=content_type,
            ACL='public-read'
        )

        # Return S3 URL
        image_url = f"https://{BUCKET_NAME}.s3.amazonaws.com/{file_name}"

        return cors_response(200, {
            'message': 'Image uploaded successfully',
            'url': image_url,
            'key': file_name
        })

    except Exception as e:
        print(f"Upload error: {str(e)}")
        return cors_response(500, {'error': str(e)})


def get_image(event):
    try:
        # Get image key from query string or path
        query_params = event.get('queryStringParameters', {}) or {}
        image_key = query_params.get('key') or event.get('pathParameters', {}).get('key', '')

        if not image_key:
            return cors_response(400, {'error': 'Image key required'})

        # Generate presigned URL (valid for 1 hour)
        presigned_url = s3.generate_presigned_url(
            'get_object',
            Params={'Bucket': BUCKET_NAME, 'Key': image_key},
            ExpiresIn=3600
        )

        return cors_response(200, {'url': presigned_url})

    except Exception as e:
        print(f"Get image error: {str(e)}")
        return cors_response(404, {'error': 'Image not found'})


def cors_response(status_code, body):
    return {
        'statusCode': status_code,
        'headers': {
            'Content-Type': 'application/json',
            'Access-Control-Allow-Origin': '*',
            'Access-Control-Allow-Headers': 'Content-Type,Authorization',
            'Access-Control-Allow-Methods': 'GET,POST,OPTIONS'
        },
        'body': json.dumps(body),
        'isBase64Encoded': False
    }