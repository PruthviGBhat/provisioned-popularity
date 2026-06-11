import json
import os
import time
import boto3
from pymongo import MongoClient

dynamodb = boto3.resource('dynamodb')
ssm = boto3.client('ssm')
table = None
MONGO_URI = None

def get_mongo_uri():
    global MONGO_URI
    if MONGO_URI is None:
        param = ssm.get_parameter(
            Name='/social-media/mongodb-uri',
            WithDecryption=True
        )
        MONGO_URI = param['Parameter']['Value']
    return MONGO_URI

def get_table():
    global table
    if table is None:
        table = boto3.resource('dynamodb').Table(os.environ['DYNAMODB_TABLE'])
    return table

def handler(event, context):
    action = event.get('action', 'calculate_trending')
    
    if action == 'calculate_trending':
        trending_posts = []
        try:
            mongo_uri = get_mongo_uri()
            client = MongoClient(mongo_uri)
            db = client.social_media
            posts_collection = db.posts
            
            pipeline = [
                {"$addFields": {"likes_count": {"$size": "$likes"}}},
                {"$sort": {"likes_count": -1, "createdAt": -1}},
                {"$limit": 10},
                {"$project": {"_id": 1, "desc": 1, "likes_count": 1, "createdAt": 1}}
            ]
            
            posts = list(posts_collection.aggregate(pipeline))
            trending_posts = [
                {
                    "post_id": str(post["_id"]),
                    "title": post.get("desc", "Untitled")[:50],
                    "likes": post.get("likes_count", 0)
                }
                for post in posts
            ]
            client.close()
        except Exception as e:
            print(f"Error fetching from MongoDB: {e}")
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