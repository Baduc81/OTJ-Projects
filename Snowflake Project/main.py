"""
Main entry point for e-commerce data pipeline
"""
import time
import sys

from config.settings import BATCH_SIZE, SLEEP_SECONDS, LOG_LEVEL, DEFAULT_FORMAT
from generators import DataGenerator
from services import S3Service, LocalService
from utils.logger import get_logger

logger = get_logger(__name__, level=LOG_LEVEL)


def main():
    """Main pipeline execution"""
    try:
        # Initialize components
        logger.info("=" * 60)
        logger.info("Starting E-Commerce Data Pipeline")
        logger.info("=" * 60)
        
        generator = DataGenerator()
        s3_service = S3Service()
        local_service = LocalService()
        
        # Generate sample data
        logger.info("\nGenerating sample data...")
        
        # Create customers
        for i in range(5):
            generator.generate_customer_event()
        
        # Create orders
        for i in range(10):
            generator.generate_order_event()
        
        stats = generator.get_stats()
        logger.info(f"✓ Generated: {stats}")
        
        print("Listing generated customers:")
        for customer in generator.get_customers_batch():
            logger.info(f"  - {customer}")
        
        print("Listing generated products:")
        for product in generator.get_products_batch():
            logger.info(f"  - {product}")

        print("\nListing generated orders:")
        for order in generator.get_orders_batch():
            logger.info(f"  - {order}")

        # Upload customers (S3 + Local)
        logger.info("\nUploading customer data...")
        customers_data = [c.to_dict() for c in generator.get_customers_batch()]
        s3_service.upload_batch("customers", "customers", customers_data, format="csv", timestamp=True)
        local_service.save_batch("customers", "customers", customers_data, format="csv", timestamp=True)
        
        # Upload orders (S3 + Local)
        logger.info("\nUploading order data...")
        orders_data, order_items_data = generator.get_orders_batch(include_items=True)
        s3_service.upload_batch("orders", "orders", orders_data, format="csv", timestamp=True)
        local_service.save_batch("orders", "orders", orders_data, format="csv", timestamp=True)
        
        # Upload order items (S3 + Local)
        if order_items_data:
            s3_service.upload_batch("order_items", "order_items", order_items_data, format="csv", timestamp=True)
            local_service.save_batch("order_items", "order_items", order_items_data, format="csv", timestamp=True)

        # Upload products (S3 + Local)
        logger.info("\nUploading product data...")
        products_data = [p.to_dict() for p in generator.get_products_batch()]
        s3_service.upload_batch("products", "products", products_data, format="csv", timestamp=True)
        local_service.save_batch("products", "products", products_data, format="csv", timestamp=True)
        
        # Show bucket stats
        logger.info("\nBucket Statistics:")
        bucket_stats = s3_service.get_bucket_stats()
        for key, value in bucket_stats.items():
            logger.info(f"  {key}: {value}")
        
        # List uploaded files on S3
        logger.info("\nUploaded Files (S3):")
        objects = s3_service.list_objects()
        for obj in objects[:10]:  # Show first 10
            logger.info(f"  - {obj}")
        
        # List saved files locally
        logger.info("\nSaved Files (Local):")
        local_files = local_service.list_files()
        for file in local_files:
            logger.info(f"  - {file}")
        
        logger.info("\n" + "=" * 60)
        logger.info("Pipeline completed successfully!")
        logger.info("=" * 60)
        
    except Exception as e:
        logger.error(f"Pipeline failed: {str(e)}", exc_info=True)
        sys.exit(1)


if __name__ == "__main__":
    main()
