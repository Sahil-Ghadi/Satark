from typing import Any, Dict, List, Optional, TypedDict


class DeepScanState(TypedDict, total=False):
    scan_id: str
    url: str
    current_step: str
    steps_log: List[Dict[str, str]]
    redirect_chain: List[str]
    whois_info: Dict[str, Any]
    ssl_info: Dict[str, Any]
    page_summary: Dict[str, Any]
    brand_guess: Optional[str]
    blocklist_hit: bool
    safe_browsing_hit: bool
    risk_score: float
    verdict: str
    evidence_list: List[str]
    final_report: Dict[str, Any]
