# E-Commerce Data Pipeline

Mini project DevOps-style để sinh dữ liệu giả lập và upload lên AWS S3.

## 📋 Cấu Trúc Project

```
.
├── config/                 # Configuration module
│   ├── __init__.py
│   └── settings.py         # Settings và environment variables
├── models/                 # Data models
│   ├── __init__.py
│   ├── customer.py         # Customer model
│   ├── order.py            # Order & OrderItem models
│   └── product.py          # Product model
├── generators/             # Data generation
│   ├── __init__.py
│   └── data_generator.py   # DataGenerator class
├── services/               # Business logic
│   ├── __init__.py
│   └── s3_service.py       # S3 upload service
├── utils/                  # Utilities
│   ├── __init__.py
│   ├── logger.py           # Logging utility
│   └── decorators.py       # Retry & monitoring decorators
├── main.py                 # Entry point
├── requirements.txt        # Dependencies
├── .env.example            # Environment variables template
└── README.md               # This file
```

## 🚀 Quick Start

### 1. Setup Environment

```bash
# Create virtual environment
python -m venv venv
.\venv\Scripts\activate

# Install dependencies
pip install -r requirements.txt

# Configure AWS credentials
cp .env.example .env
# Edit .env with your AWS credentials
```

### 2. Configure AWS Credentials

Có 3 cách configure:

**Option A: File `.env`**
```
AWS_ACCESS_KEY_ID=your_key
AWS_SECRET_ACCESS_KEY=your_secret
S3_BUCKET=your-bucket
```

**Option B: AWS CLI**
```bash
aws configure
```

**Option C: Environment Variables**
```bash
set AWS_ACCESS_KEY_ID=your_key
set AWS_SECRET_ACCESS_KEY=your_secret
```

### 3. Run Pipeline

```bash
python main.py
```

## 📚 Module Details

### `config/settings.py`
- Load environment variables
- Central configuration management

### `models/`
- `Customer`: Customer entity với methods `to_dict()`, `to_json()`
- `Product`: Product entity
- `Order` & `OrderItem`: Order objects với relationships

### `generators/data_generator.py`
**DataGenerator class** - Sinh dữ liệu:
- `generate_customer_event()` - Tạo hoặc cập nhật customer
- `generate_order_event()` - Tạo hoặc cập nhật order
- `get_stats()` - Lấy thống kê

### `services/s3_service.py`
**S3Service class** - Upload dữ liệu lên S3:

#### Upload Methods
```python
# Upload JSON
s3_service.upload_json(data, "customers.json")

# Upload CSV
s3_service.upload_csv(data, "orders.csv")

# Upload Parquet
s3_service.upload_parquet(data, "events.parquet")

# Upload batch (auto format)
s3_service.upload_batch(data, format="json", timestamp=True)
```

#### Utility Methods
```python
# List objects
objects = s3_service.list_objects(prefix="2024")

# Delete object
s3_service.delete_object("batch_20240101.json")

# Get object size
size = s3_service.get_object_size("batch_20240101.json")

# Get bucket statistics
stats = s3_service.get_bucket_stats()
```

#### Features
- ✅ Retry logic với exponential backoff
- ✅ Support JSON, CSV, Parquet formats
- ✅ Optional compression (gzip)
- ✅ Error handling & logging
- ✅ S3 bucket statistics

### `utils/`
- **logger.py**: Centralized logging
- **decorators.py**: `@retry()` và `@log_execution()` decorators

## 💡 Usage Examples

### Example 1: Upload Customers
```python
from generators import DataGenerator
from services import S3Service

generator = DataGenerator()
s3_service = S3Service()

# Generate data
for i in range(10):
    generator.generate_customer_event()

# Get and upload
customers = [c.to_dict() for c in generator.get_customers_batch()]
s3_service.upload_batch(customers, format="csv", timestamp=True)
```

### Example 2: Upload Orders as Parquet
```python
# Generate orders
for i in range(20):
    generator.generate_order_event()

# Upload
orders = [o.to_dict() for o in generator.get_orders_batch()]
s3_service.upload_batch(orders, format="parquet")
```

### Example 3: Manage S3 Objects
```python
s3_service = S3Service()

# List files
files = s3_service.list_objects()
print(files)

# Get bucket stats
stats = s3_service.get_bucket_stats()
print(f"Total objects: {stats['total_objects']}")
print(f"Total size: {stats['total_size_mb']} MB")

# Delete old file
s3_service.delete_object("old_batch.json")
```

## 🔧 Configuration

### Environment Variables

| Variable | Default | Description |
|----------|---------|-------------|
| AWS_REGION | us-east-1 | AWS region |
| S3_BUCKET | my-ecommerce-bucket | S3 bucket name |
| S3_PREFIX | ecommerce-data | S3 prefix/folder |
| BATCH_SIZE | 10 | Batch size |
| LOG_LEVEL | INFO | Logging level |
| MAX_RETRIES | 3 | Max retry attempts |

## 🎯 Features

✅ **Modular Architecture** - Separation of concerns
✅ **Error Handling** - Retry logic, try-except
✅ **Logging** - Centralized logging dengan levels
✅ **Data Models** - Type-safe data classes
✅ **Configuration Management** - Environment-based config
✅ **S3 Integration** - Multiple format support
✅ **Decorators** - Reusable cross-cutting concerns

## 📝 Best Practices

1. **Always use models** - Không dùng raw dicts
2. **Check logs** - Enable DEBUG mode nếu cần troubleshoot
3. **Handle credentials** - Không commit `.env` file
4. **Use timestamps** - Auto-timestamp filenames để avoid overwrites
5. **Batch processing** - Upload trong batches, không one-by-one

## 🐛 Troubleshooting

**Q: "AWS credentials not found"**
- Check `.env` file hoặc AWS CLI config

**Q: "Access denied to S3 bucket"**
- Verify IAM permissions (s3:GetObject, s3:PutObject, etc.)

**Q: "Connection timeout"**
- Check AWS_REGION setting
- Verify internet connection

## 📦 Next Steps

1. Customize models cho nhu cầu
2. Add database layer (PostgreSQL, DynamoDB)
3. Add scheduling (APScheduler, Airflow)
4. Add unit tests
5. Add data validation (Pydantic, marshmallow)

---

**Built with ❤️ for DevOps enthusiasts**
