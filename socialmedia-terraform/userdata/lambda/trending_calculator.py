import json
import os
import time
import boto3

dynamodb = boto3.resource('dynamodb')
table = None

def get_table():
    global table
    if table is None:
        table = boto3.resource('dynamodb').Table(os.environ['DYNAMODB_TABLE'])
    return table

def handler(event, context):
    action = event.get('action', 'calculate_trending')
    
    if action == 'calculate_trending':
        # Fallback trending data - in production, backend API would calculate this
        trending_posts = [
            {"post_id": "sample1", "title": "Sample trending post 1", "likes": 100},
            {"post_id": "sample2", "title": "Sample trending post 2", "likes": 50}
        ]
        
        ddb_table = get_table()
        ddb_table.put_item(Item={
            'meta_key': 'trending_posts',
            'data': json.dumps(trending_posts),
            'updated_at': int(time.time())
        })
        print("Trending posts updated.")
    else:
        print("Unknown action")
    
    return {'statusCode': 200}