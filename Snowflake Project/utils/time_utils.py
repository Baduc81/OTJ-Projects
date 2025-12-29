"""
Timezone utilities
"""
from datetime import datetime
from typing import Optional

import pytz

from config.settings import TIMEZONE


def get_timezone(name: Optional[str] = None):
    """Return pytz timezone; defaults to configured TIMEZONE."""
    return pytz.timezone(name or TIMEZONE)


def now_tz(name: Optional[str] = None) -> datetime:
    """Current time in configured timezone (aware datetime)."""
    tz = get_timezone(name)
    return datetime.now(tz)


def format_ts_filename(dt: Optional[datetime] = None, name: Optional[str] = None) -> str:
    """Format timestamp suitable for filenames in configured timezone."""
    if dt is None:
        dt = now_tz(name)
    return dt.strftime("%Y%m%d_%H%M%S")
