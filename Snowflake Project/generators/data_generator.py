"""
Data generator for simulating e-commerce data
"""
import random
import uuid
from typing import Dict, Tuple, List, Optional
from faker import Faker

from models import Customer, Order, OrderItem, Product
from utils.logger import get_logger
from utils.time_utils import now_tz

logger = get_logger(__name__)

# Constants
ORDER_STATUSES = ["CREATED", "PAID", "SHIPPED", "CANCELED"]


class DataGenerator:
    """Generate realistic e-commerce data"""
    
    def __init__(self):
        """Initialize data generator"""
        self.fake = Faker()
        self.customers: Dict[str, Customer] = {}
        self.orders: Dict[str, Order] = {}
        self.products = {
            1: Product(1, "Laptop", "Electronics", 1200),
            2: Product(2, "Phone", "Electronics", 800),
            3: Product(3, "Headphones", "Accessories", 150),
            4: Product(4, "Keyboard", "Accessories", 100),
        }
        logger.info("DataGenerator initialized with %d products", len(self.products))
    
    def generate_customer_event(self) -> Customer:
        """
        Generate customer event (new or update)
        
        Returns:
            Customer object
        """
        if self.customers and random.random() < 0.3:
            # UPDATE customer
            customer_id = random.choice(list(self.customers.keys()))
            customer = self.customers[customer_id]
            customer.email = self.fake.email()
            logger.debug("Updated customer %s", customer_id)
        else:
            # NEW customer
            customer_id = str(uuid.uuid4())
            customer = Customer(
                customer_id=customer_id,
                name=self.fake.name(),
                email=self.fake.email(),
                created_at=now_tz()
            )
            self.customers[customer_id] = customer
            logger.debug("Created new customer %s", customer_id)
        
        return customer
    
    def generate_order_event(self) -> Tuple[Order, Optional[List[OrderItem]]]:
        """
        Generate order event (new or status update)
        
        Returns:
            Tuple of (Order object, Order items list or None)
        """
        if not self.customers:
            logger.warning("No customers available to create order")
            return None, None
        
        if self.orders and random.random() < 0.3:
            # UPDATE order status
            order_id = random.choice(list(self.orders.keys()))
            order = self.orders[order_id]
            order.order_status = random.choice(ORDER_STATUSES)
            order.order_updated_at = now_tz()
            logger.debug("Updated order %s status to %s", order_id, order.order_status)
            return order, None
        else:
            # NEW order
            order_id = str(uuid.uuid4())
            customer_id = random.choice(list(self.customers.keys()))
            order = Order(
                order_id=order_id,
                customer_id=customer_id,
                order_status="CREATED",
                order_created_at=now_tz(),
                order_updated_at=now_tz()
            )
            self.orders[order_id] = order
            
            # Generate order items
            items = []
            for _ in range(random.randint(1, 3)):
                product_id = random.choice(list(self.products.keys()))
                product = self.products[product_id]
                item = OrderItem(
                    order_item_id=str(uuid.uuid4()),
                    order_id=order_id,
                    product_id=product.product_id,
                    quantity=random.randint(1, 3),
                    item_price=product.price,
                    order_item_created_at=now_tz(),
                    order_item_updated_at=now_tz()
                )
                items.append(item)
            
            order.items = items
            logger.debug("Created new order %s with %d items", order_id, len(items))
            return order, items
    
    def get_customers_batch(self, limit: Optional[int] = None) -> List[Customer]:
        """Get batch of customers"""
        customers = list(self.customers.values())
        if limit:
            customers = customers[:limit]
        return customers
    
    def get_orders_batch(
        self,
        limit: Optional[int] = None,
        include_items: bool = False,
    ):
        """
        Get batch of orders.
        
        When include_items=True, returns a tuple:
          (orders_without_items_field, exploded_items)
        where:
          - orders_without_items_field: List[Dict] of order fields WITHOUT 'items'
          - exploded_items: List[Dict] of order item rows (one per item)
        
        When include_items=False (default), returns List[Order] objects.
        """
        orders = list(self.orders.values())
        if limit:
            orders = orders[:limit]

        if include_items:
            orders_clean: List[Dict] = []
            items_rows: List[Dict] = []

            for o in orders:
                # Collect item rows
                if getattr(o, "items", None):
                    for it in o.items:
                        items_rows.append(it.to_dict())

                # Build order dict without 'items' to avoid nested lists in CSV
                od = o.to_dict()
                od.pop("items", None)
                orders_clean.append(od)

            return orders_clean, items_rows

        # Default: return Order objects
        return orders
    
    def get_products_batch(self, limit: Optional[int] = None) -> List[Product]:
        """Get batch of products"""
        products = list(self.products.values())
        if limit:
            products = products[:limit]
        return products
    
    def get_stats(self) -> Dict:
        """Get generator statistics"""
        return {
            "total_customers": len(self.customers),
            "total_orders": len(self.orders),
            "total_products": len(self.products),
            "timestamp": now_tz().isoformat()
        }
