"""
AWS S3 Service for uploading data
"""
import json
import io
import pandas as pd
from datetime import datetime
from typing import List, Dict, Optional, Any
from pathlib import Path

import boto3
from botocore.exceptions import ClientError, NoCredentialsError

from config.settings import (
    AWS_REGION, AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY,
    S3_BUCKET, S3_PREFIX, MAX_RETRIES, RETRY_BACKOFF_FACTOR
)
from utils.logger import get_logger
from utils.decorators import retry, log_execution
from utils.time_utils import format_ts_filename, now_tz

logger = get_logger(__name__)


class S3Service:
    """Service for uploading data to AWS S3"""
    
    def __init__(
        self,
        bucket: str = S3_BUCKET,
        region: str = AWS_REGION,
        prefix: str = S3_PREFIX,
        access_key: Optional[str] = AWS_ACCESS_KEY_ID,
        secret_key: Optional[str] = AWS_SECRET_ACCESS_KEY
    ):
        """
        Initialize S3 service
        
        Args:
            bucket: S3 bucket name
            region: AWS region
            prefix: S3 prefix/path
            access_key: AWS access key ID
            secret_key: AWS secret access key
        """
        self.bucket = bucket
        self.prefix = prefix
        self.region = region
        
        try:
            # Create S3 client
            session = boto3.Session(
                region_name=region,
                aws_access_key_id=access_key,
                aws_secret_access_key=secret_key
            )
            self.s3_client = session.client("s3")
            self.s3_resource = session.resource("s3")
            
            # Test connection
            self.s3_client.head_bucket(Bucket=bucket)
            logger.info("✓ Connected to S3 bucket: %s (region: %s)", bucket, region)
        except NoCredentialsError:
            logger.error("AWS credentials not found. Please configure AWS credentials.")
            raise
        except ClientError as e:
            logger.error("Failed to connect to S3 bucket: %s", str(e))
            raise
    
    @retry(max_attempts=MAX_RETRIES, backoff_factor=RETRY_BACKOFF_FACTOR)
    @log_execution
    def upload_json(
        self,
        data: List[Dict[str, Any]],
        object_key: str,
        compress: bool = False
    ) -> str:
        """
        Upload data as JSON to S3
        
        Args:
            data: List of dictionaries to upload
            object_key: S3 object key (filename)
            compress: Whether to compress the file
        
        Returns:
            S3 path (s3://bucket/key)
        """
        try:
            json_content = json.dumps(data, indent=2, default=str)
            
            if compress:
                import gzip
                json_bytes = json_content.encode('utf-8')
                json_content = gzip.compress(json_bytes)
                object_key = f"{object_key}.gz"
            
            full_key = f"{self.prefix}/{object_key}"
            
            self.s3_client.put_object(
                Bucket=self.bucket,
                Key=full_key,
                Body=json_content if isinstance(json_content, bytes) else json_content.encode('utf-8'),
                ContentType="application/json"
            )
            
            s3_path = f"s3://{self.bucket}/{full_key}"
            logger.info("✓ Uploaded JSON to %s (%d records)", s3_path, len(data))
            return s3_path
        except Exception as e:
            logger.error("Failed to upload JSON to S3: %s", str(e))
            raise
    
    @retry(max_attempts=MAX_RETRIES, backoff_factor=RETRY_BACKOFF_FACTOR)
    @log_execution
    def upload_csv(
        self,
        data: List[Dict[str, Any]],
        object_key: str,
        compress: bool = False
    ) -> str:
        """
        Upload data as CSV to S3
        
        Args:
            data: List of dictionaries to upload
            object_key: S3 object key (filename)
            compress: Whether to compress the file
        
        Returns:
            S3 path (s3://bucket/key)
        """
        try:
            df = pd.DataFrame(data)
            csv_buffer = io.StringIO()
            df.to_csv(csv_buffer, index=False)
            csv_content = csv_buffer.getvalue()
            
            if compress:
                import gzip
                csv_bytes = csv_content.encode('utf-8')
                csv_content = gzip.compress(csv_bytes)
                object_key = f"{object_key}.gz"
            
            full_key = f"{self.prefix}/{object_key}"
            
            self.s3_client.put_object(
                Bucket=self.bucket,
                Key=full_key,
                Body=csv_content if isinstance(csv_content, bytes) else csv_content.encode('utf-8'),
                ContentType="text/csv"
            )
            
            s3_path = f"s3://{self.bucket}/{full_key}"
            logger.info("✓ Uploaded CSV to %s (%d records)", s3_path, len(data))
            return s3_path
        except Exception as e:
            logger.error("Failed to upload CSV to S3: %s", str(e))
            raise
    
    @retry(max_attempts=MAX_RETRIES, backoff_factor=RETRY_BACKOFF_FACTOR)
    @log_execution
    def upload_parquet(
        self,
        data: List[Dict[str, Any]],
        object_key: str,
        compress: str = "snappy"
    ) -> str:
        """
        Upload data as Parquet to S3
        
        Args:
            data: List of dictionaries to upload
            object_key: S3 object key (filename)
            compress: Compression codec (snappy, gzip, brotli, lz4, zstd)
        
        Returns:
            S3 path (s3://bucket/key)
        """
        try:
            df = pd.DataFrame(data)
            parquet_buffer = io.BytesIO()
            df.to_parquet(parquet_buffer, index=False, compression=compress)
            parquet_content = parquet_buffer.getvalue()
            
            full_key = f"{self.prefix}/{object_key}"
            
            self.s3_client.put_object(
                Bucket=self.bucket,
                Key=full_key,
                Body=parquet_content,
                ContentType="application/octet-stream"
            )
            
            s3_path = f"s3://{self.bucket}/{full_key}"
            logger.info("✓ Uploaded Parquet to %s (%d records)", s3_path, len(data))
            return s3_path
        except Exception as e:
            logger.error("Failed to upload Parquet to S3: %s", str(e))
            raise
    
    @log_execution
    def upload_batch(
        self,
        folder: str,
        filename: str,
        data: List[Dict[str, Any]],
        format: str = "json",
        timestamp: bool = True,
        **kwargs
    ) -> str:
        """
        Upload batch of data in specified format to a specific S3 folder
        
        Args:
            folder: S3 folder name (relative to prefix)
            filename: Base filename without extension
            data: Data to upload
            format: File format (json, csv, parquet)
            timestamp: Whether to add timestamp to filename
            **kwargs: Additional arguments for specific format
        
        Returns:
            S3 path (s3://bucket/prefix/folder/filename)
        """
        if format not in ["json", "csv", "parquet"]:
            raise ValueError(f"Unsupported format: {format}")
        
        # Generate object key with folder
        ts = format_ts_filename() if timestamp else ""
        base_filename = f"{filename}_{ts}" if ts else filename
        object_key = f"{folder}/{base_filename}.{format}"
        
        # Upload based on format
        if format == "json":
            return self.upload_json(data, object_key, **kwargs)
        elif format == "csv":
            return self.upload_csv(data, object_key, **kwargs)
        elif format == "parquet":
            return self.upload_parquet(data, object_key, **kwargs)
    
    @log_execution
    def list_objects(self, prefix: Optional[str] = None) -> List[str]:
        """
        List objects in S3 bucket
        
        Args:
            prefix: Optional prefix filter
        
        Returns:
            List of object keys
        """
        try:
            search_prefix = f"{self.prefix}/{prefix}" if prefix else self.prefix
            response = self.s3_client.list_objects_v2(Bucket=self.bucket, Prefix=search_prefix)
            
            objects = []
            if "Contents" in response:
                objects = [obj["Key"] for obj in response["Contents"]]
            
            logger.info("Found %d objects with prefix: %s", len(objects), search_prefix)
            return objects
        except Exception as e:
            logger.error("Failed to list objects: %s", str(e))
            raise
    
    @log_execution
    def delete_object(self, object_key: str) -> bool:
        """
        Delete object from S3
        
        Args:
            object_key: S3 object key to delete
        
        Returns:
            True if successful
        """
        try:
            full_key = f"{self.prefix}/{object_key}"
            self.s3_client.delete_object(Bucket=self.bucket, Key=full_key)
            logger.info("✓ Deleted object: %s", full_key)
            return True
        except Exception as e:
            logger.error("Failed to delete object: %s", str(e))
            raise
    
    @log_execution
    def get_object_size(self, object_key: str) -> int:
        """
        Get object size in bytes
        
        Args:
            object_key: S3 object key
        
        Returns:
            Object size in bytes
        """
        try:
            full_key = f"{self.prefix}/{object_key}"
            response = self.s3_client.head_object(Bucket=self.bucket, Key=full_key)
            size = response["ContentLength"]
            logger.debug("Object %s size: %d bytes", full_key, size)
            return size
        except Exception as e:
            logger.error("Failed to get object size: %s", str(e))
            raise
    
    def get_bucket_stats(self) -> Dict:
        """
        Get bucket statistics
        
        Returns:
            Dictionary with bucket stats
        """
        try:
            response = self.s3_client.list_objects_v2(Bucket=self.bucket, Prefix=self.prefix)
            
            total_size = 0
            total_objects = 0
            
            if "Contents" in response:
                total_objects = len(response["Contents"])
                total_size = sum(obj["Size"] for obj in response["Contents"])
            
            stats = {
                "bucket": self.bucket,
                "prefix": self.prefix,
                "total_objects": total_objects,
                "total_size_mb": round(total_size / (1024 * 1024), 2),
                "timestamp": now_tz().isoformat()
            }
            
            logger.info("Bucket stats: %s", stats)
            return stats
        except Exception as e:
            logger.error("Failed to get bucket stats: %s", str(e))
            raise
