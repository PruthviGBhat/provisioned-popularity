#!/bin/bash
exec > /var/log/user-data.log 2>&1
set -x

yum update -y
curl -fsSL https://rpm.nodesource.com/setup_18.x | bash -
yum install -y nodejs git
npm install -g pm2

mkdir -p /app
cd /app
git clone https://github.com/Faizan2911/Social-Media-Web-App-Mern-Stack- .   
cd Server
sed -i '/const app = express();/a app.get("\/health", (req, res) => res.status(200).send("OK"));' /app/Server/index.js
npm install

cat > /app/Server/.env << EOF
PORT=5000
NODE_ENV=production
MONGO_DB=${mongodb_uri}
JWT_KEY=${jwt_secret}
S3_BUCKET_NAME=${s3_images_bucket}
AWS_REGION=${aws_region}
DYNAMODB_TABLE=${dynamodb_table}
EOF

pm2 start index.js --name "social-media-backend"
pm2 startup
pm2 save