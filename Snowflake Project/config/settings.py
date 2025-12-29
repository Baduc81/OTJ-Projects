"""
Configuration module for S3 Data Pipeline
"""
import os
from dotenv import load_dotenv

load_dotenv()

# AWS Configuration
AWS_REGION = os.getenv("AWS_REGION", "us-east-1")
AWS_ACCESS_KEY_ID = os.getenv("AWS_ACCESS_KEY_ID")
AWS_SECRET_ACCESS_KEY = os.getenv("AWS_SECRET_ACCESS_KEY")
S3_BUCKET = os.getenv("S3_BUCKET", "my-ecommerce-bucket")
S3_PREFIX = os.getenv("S3_PREFIX", "ecommerce-data")

# Application Configuration
BATCH_SIZE = int(os.getenv("BATCH_SIZE", 10))
SLEEP_SECONDS = int(os.getenv("SLEEP_SECONDS", 5))
LOG_LEVEL = os.getenv("LOG_LEVEL", "INFO")

# Data Configuration
DATA_FORMATS = ["json", "csv", "parquet"]  # Supported formats
DEFAULT_FORMAT = os.getenv("DEFAULT_FORMAT", "json")

# Time Configuration
# Default application timezone (Vietnam)
TIMEZONE = os.getenv("TIMEZONE", "Asia/Ho_Chi_Minh")

# Retry Configuration
MAX_RETRIES = int(os.getenv("MAX_RETRIES", 3))
RETRY_BACKOFF_FACTOR = float(os.getenv("RETRY_BACKOFF_FACTOR", 2.0))

# Environment
ENVIRONMENT = os.getenv("ENVIRONMENT", "development")
DEBUG = os.getenv("DEBUG", "False").lower() == "true"
