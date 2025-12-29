"""
Local file service for saving data to local directory
"""
import csv
import json
from pathlib import Path
from typing import List, Dict, Any, Optional

import pandas as pd

from utils.logger import get_logger
from utils.time_utils import format_ts_filename

logger = get_logger(__name__)


class LocalService:
    """Service for saving data to local filesystem"""
    
    def __init__(self, base_path: str = "data"):
        """
        Initialize local service
        
        Args:
            base_path: Base directory for saving files
        """
        self.base_path = Path(base_path)
        self.base_path.mkdir(parents=True, exist_ok=True)
        logger.info("✓ Local service initialized at: %s", self.base_path.absolute())
    
    def save_csv(
        self,
        data: List[Dict[str, Any]],
        subfolder: str,
        filename: str,
        timestamp: bool = False
    ) -> str:
        """
        Save data as CSV file
        
        Args:
            data: List of dictionaries
            subfolder: Subfolder name (e.g., 'customers', 'orders')
            filename: File name without extension
            timestamp: Whether to add timestamp to filename
        
        Returns:
            Full path to saved file
        """
        # Create subfolder
        folder = self.base_path / subfolder
        folder.mkdir(parents=True, exist_ok=True)
        
        # Build filename
        if timestamp:
            filename_with_ts = f"{filename}_{format_ts_filename()}.csv"
        else:
            filename_with_ts = f"{filename}.csv"
        
        filepath = folder / filename_with_ts
        
        # Save CSV
        try:
            df = pd.DataFrame(data)
            df.to_csv(filepath, index=False)
            logger.info("✓ Saved CSV: %s (rows: %d)", filepath, len(data))
            return str(filepath)
        except Exception as e:
            logger.error("Failed to save CSV %s: %s", filepath, str(e))
            raise
    
    def save_json(
        self,
        data: List[Dict[str, Any]],
        subfolder: str,
        filename: str,
        timestamp: bool = False
    ) -> str:
        """
        Save data as JSON file
        
        Args:
            data: List of dictionaries
            subfolder: Subfolder name
            filename: File name without extension
            timestamp: Whether to add timestamp to filename
        
        Returns:
            Full path to saved file
        """
        # Create subfolder
        folder = self.base_path / subfolder
        folder.mkdir(parents=True, exist_ok=True)
        
        # Build filename
        if timestamp:
            filename_with_ts = f"{filename}_{format_ts_filename()}.json"
        else:
            filename_with_ts = f"{filename}.json"
        
        filepath = folder / filename_with_ts
        
        # Save JSON
        try:
            with open(filepath, 'w', encoding='utf-8') as f:
                json.dump(data, f, indent=2, default=str)
            logger.info("✓ Saved JSON: %s (rows: %d)", filepath, len(data))
            return str(filepath)
        except Exception as e:
            logger.error("Failed to save JSON %s: %s", filepath, str(e))
            raise
    
    def save_parquet(
        self,
        data: List[Dict[str, Any]],
        subfolder: str,
        filename: str,
        timestamp: bool = False
    ) -> str:
        """
        Save data as Parquet file
        
        Args:
            data: List of dictionaries
            subfolder: Subfolder name
            filename: File name without extension
            timestamp: Whether to add timestamp to filename
        
        Returns:
            Full path to saved file
        """
        # Create subfolder
        folder = self.base_path / subfolder
        folder.mkdir(parents=True, exist_ok=True)
        
        # Build filename
        if timestamp:
            filename_with_ts = f"{filename}_{format_ts_filename()}.parquet"
        else:
            filename_with_ts = f"{filename}.parquet"
        
        filepath = folder / filename_with_ts
        
        # Save Parquet
        try:
            df = pd.DataFrame(data)
            df.to_parquet(filepath, index=False)
            logger.info("✓ Saved Parquet: %s (rows: %d)", filepath, len(data))
            return str(filepath)
        except Exception as e:
            logger.error("Failed to save Parquet %s: %s", filepath, str(e))
            raise
    
    def save_batch(
        self,
        subfolder: str,
        filename: str,
        data: List[Dict[str, Any]],
        format: str = "csv",
        timestamp: bool = False
    ) -> str:
        """
        Save batch of data in specified format
        
        Args:
            subfolder: Subfolder name
            filename: File name without extension
            data: Data to save
            format: Format ('csv', 'json', 'parquet')
            timestamp: Whether to add timestamp
        
        Returns:
            Full path to saved file
        """
        if not data:
            logger.warning("No data to save for %s/%s", subfolder, filename)
            return None
        
        format = format.lower()
        
        if format == "csv":
            return self.save_csv(data, subfolder, filename, timestamp)
        elif format == "json":
            return self.save_json(data, subfolder, filename, timestamp)
        elif format == "parquet":
            return self.save_parquet(data, subfolder, filename, timestamp)
        else:
            raise ValueError(f"Unsupported format: {format}")
    
    def list_files(self, subfolder: Optional[str] = None) -> List[str]:
        """
        List all saved files
        
        Args:
            subfolder: Specific subfolder to list (None = all)
        
        Returns:
            List of file paths
        """
        if subfolder:
            folder = self.base_path / subfolder
            if not folder.exists():
                return []
            files = sorted(folder.glob("*"))
        else:
            files = sorted(self.base_path.rglob("*"))
        
        return [str(f) for f in files if f.is_file()]
