import json
import os
import time
import boto3
from datetime import datetime, timezone
import urllib.request

dynamodb = boto3.resource('dynamodb')
table = dynamodb.Table(os.environ['DYNAMODB_TABLE'])
MONGO_URI = os.environ.get('MONGO_URI')   # will be set manually after apply

def handler(event, context):
    action = event.get('action', 'calculate_trending')
    
    if action == 'calculate_trending':
        # In a real app, we'd query MongoDB for most liked posts in the last 24h.
        # For now, we'll call the backend's trending endpoint, or just store a timestamp.
        if MONGO_URI:
            # Insert logic to connect to MongoDB and compute trending
            pass
        # Store dummy trending data (replace with real calculation later)
        table.put_item(Item={
            'meta_key': 'trending_posts',
            'data': json.dumps([
                {"post_id": "sample1", "title": "Sample trending post 1", "likes": 100},
                {"post_id": "sample2", "title": "Sample trending post 2", "likes": 50}
            ]),
            'updated_at': int(time.time())
        })
        print("Trending posts updated.")
    else:
        print("Unknown action")
    
    return {'statusCode': 200}