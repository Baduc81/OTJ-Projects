"""
Product model
"""
from dataclasses import dataclass, asdict
from typing import Dict, Any


@dataclass
class Product:
    """Product entity"""
    product_id: int
    name: str
    category: str
    price: float
    
    def to_dict(self) -> Dict[str, Any]:
        """Convert to dictionary"""
        return asdict(self)
    
    def to_json(self) -> str:
        """Convert to JSON string"""
        import json
        return json.dumps(self.to_dict())
