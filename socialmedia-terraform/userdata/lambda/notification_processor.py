import json, os, time, boto3

dynamodb = boto3.resource('dynamodb')
table = dynamodb.Table(os.environ['DYNAMODB_TABLE'])

def handler(event, context):
    for record in event.get('Records', []):
        try:
            body = json.loads(record['body'])
            # If the message comes from SNS (wrapped), extract it
            if isinstance(body, dict) and 'Message' in body:
                message = json.loads(body['Message'])
            else:
                message = body   # Raw JSON directly from SQS

            user_id = message['user_id']
            notification_type = message['type']
            content = message.get('content', '')
            from_user = message.get('from_user', '')

            item = {
                'user_id': user_id,
                'created_at': int(time.time()),
                'type': notification_type,
                'content': content,
                'from_user': from_user,
                'read': False,
                'expires_at': int(time.time()) + 30*24*60*60
            }

            table.put_item(Item=item)
        except Exception as e:
            print(f"Error processing record: {e}")
            raise e

    return {'statusCode': 200}