"""
Order models
"""
from dataclasses import dataclass, asdict, field
from datetime import datetime
from typing import Dict, Any, List


@dataclass
class OrderItem:
    """Order item entity"""
    order_item_id: str
    order_id: str
    product_id: int
    quantity: int
    item_price: float
    order_item_created_at: datetime
    order_item_updated_at: datetime
    
    def to_dict(self) -> Dict[str, Any]:
        """Convert to dictionary"""
        data = asdict(self)
        data["order_item_created_at"] = self.order_item_created_at.isoformat()
        data["order_item_updated_at"] = self.order_item_updated_at.isoformat()
        return data


@dataclass
class Order:
    """Order entity"""
    order_id: str
    customer_id: str
    order_status: str
    order_created_at: datetime
    order_updated_at: datetime
    items: List[OrderItem] = field(default_factory=list)
    
    def to_dict(self) -> Dict[str, Any]:
        """Convert to dictionary"""
        return {
            "order_id": self.order_id,
            "customer_id": self.customer_id,
            "order_status": self.order_status,
            "order_created_at": self.order_created_at.isoformat(),
            "order_updated_at": self.order_updated_at.isoformat()
        }
    
    def to_json(self) -> str:
        """Convert to JSON string"""
        import json
        return json.dumps(self.to_dict())
