import express from 'express';
import multer from 'multer';
import { S3Client, PutObjectCommand } from "@aws-sdk/client-s3";
import { v4 as uuidv4 } from 'uuid';
import path from 'path';

const router = express.Router();

const storage = multer.memoryStorage();
const upload = multer({ storage: storage });

const s3Client = new S3Client({
  region: process.env.AWS_REGION || "ap-south-1"
});

router.post('/', upload.single("file"), async (req, res) => {
  try {
    if (!req.file) {
      return res.status(400).json({ error: "No file provided" });
    }

    const bucket = process.env.S3_BUCKET_NAME;
    if (!bucket) {
      return res.status(500).json({ error: "S3 bucket not configured" });
    }

    const ext = path.extname(req.file.originalname) || '.jpg';
    const key = `uploads/${new Date().toISOString().split('T')[0]}/${uuidv4()}${ext}`;

    const command = new PutObjectCommand({
      Bucket: bucket,
      Key: key,
      Body: req.file.buffer,
      ContentType: req.file.mimetype,
      ACL: 'public-read'
    });

    await s3Client.send(command);

    const imageUrl = `https://${bucket}.s3.amazonaws.com/${key}`;
    
    res.status(200).json({ 
      message: "File uploaded successfully", 
      url: imageUrl,
      key: key
    });
  } catch (error) {
    console.log(error);
    res.status(500).json({ error: "Upload failed" });
  }
});

export default router;