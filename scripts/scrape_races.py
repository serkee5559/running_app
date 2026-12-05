#!/usr/bin/env python3
"""
국내 마라톤/트레일 러닝 대회 정보 자동 수집 스크립트
- 환경 변수 RACE_SOURCE_URL로 지정된 일정 페이지에서 테이블 데이터를 수집·정규화해 data/races.json으로 저장합니다.
- 외부 접속 실패 또는 URL 미설정 시 기존 data/races.json 데이터를 보존합니다.
"""

from __future__ import annotations

import hashlib
import json
import os
import re
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any

import requests
from bs4 import BeautifulSoup

ROOT_DIR = Path(__file__).resolve().parent.parent
OUTPUT_PATH = ROOT_DIR / "data" / "races.json"
KST = timezone(timedelta(hours=9))

REGION_KEYWORDS = {
    "서울": ["서울"],
    "경기": ["경기", "수원", "성남", "용인", "고양", "부천", "안산", "화성", "남양주", "파주", "평택", "의정부", "하남", "광명", "김포", "구리", "양평", "여주", "가평", "포천", "동두천"],
    "인천": ["인천", "송도", "영종", "강화"],
    "부산": ["부산", "해운대", "광안리", "다대포"],
    "대구": ["대구"],
    "강원": ["강원", "춘천", "강릉", "속초", "원주", "평창", "홍천", "정선", "고성"],
    "제주": ["제주", "서귀포"],
}


def normalize_region(raw_region: str, title: str = "") -> str:
    combined = f"{raw_region} {title}"
    for standard, keywords in REGION_KEYWORDS.items():
        if any(kw in combined for kw in keywords):
            return standard
    cleaned = raw_region.strip()
    return cleaned[:2] if len(cleaned) >= 2 else "기타"


def normalize_distances(raw_dist: str) -> str:
    text = re.sub(r"\s+", " ", raw_dist).strip()
    text = text.replace("Full", "풀").replace("full", "풀")
    text = text.replace("Half", "하프").replace("half", "하프")
    return text or "미정"


def make_race_id(month: int, title: str) -> str:
    normalized = re.sub(r"[^가-힣a-zA-Z0-9]", "", title).lower()
    digest = hashlib.sha1(f"{month}:{normalized}".encode("utf-8")).hexdigest()[:8]
    return f"m{month}_{digest}"


def load_existing_races() -> list[dict[str, Any]]:
    if not OUTPUT_PATH.exists():
        return []
    try:
        data = json.loads(OUTPUT_PATH.read_text(encoding="utf-8"))
        return data.get("races", [])
    except Exception:
        return []


def fetch_remote_schedule(source_url: str) -> list[dict[str, Any]]:
    """
    지정된 대회 일정 HTML 페이지의 <table> 행을 파싱합니다.
    컬럼 순서 예시: [날짜, 대회명, 종목, 지역]
    """
    headers = {"User-Agent": "RunningInfoBot/1.0"}
    resp = requests.get(source_url, headers=headers, timeout=15)
    resp.raise_for_status()

    if resp.encoding is None or resp.encoding.lower() == "iso-8859-1":
        resp.encoding = resp.apparent_encoding or "utf-8"

    soup = BeautifulSoup(resp.text, "html.parser")
    results: list[dict[str, Any]] = []

    for row in soup.select("table tr"):
        cols = [c.get_text(" ", strip=True) for c in row.find_all(["td", "th"])]
        if len(cols) < 4:
            continue

        date_match = re.search(r"(\d{1,2})\s*[./월]\s*(\d{1,2})", cols[0])
        if not date_match:
            continue

        month = int(date_match.group(1))
        day = int(date_match.group(2))
        if not (1 <= month <= 12 and 1 <= day <= 31):
            continue

        title = cols[1].strip()
        if len(title) < 2:
            continue

        distances = normalize_distances(cols[2])
        region = normalize_region(cols[3], title)

        link_tag = row.find("a", href=True)
        race_url = link_tag["href"].strip() if link_tag else ""

        results.append(
            {
                "id": make_race_id(month, title),
                "title": title,
                "month": month,
                "dateText": f"{month}월 {day}일",
                "distances": distances,
                "region": region,
                "rating": None,
                "reviewCount": 0,
                "description": f"{month}월 {day}일 {region} 지역에서 열리는 러닝 대회입니다.",
                "url": race_url,
            }
        )

    return results


def merge_races(
    existing: list[dict[str, Any]], scraped: list[dict[str, Any]]
) -> list[dict[str, Any]]:
    by_key: dict[str, dict[str, Any]] = {}

    for item in existing:
        key = f"{item.get('month')}_{re.sub(r'\\s+', '', item.get('title', ''))}"
        by_key[key] = item

    for item in scraped:
        key = f"{item.get('month')}_{re.sub(r'\\s+', '', item.get('title', ''))}"
        if key in by_key:
            prev = by_key[key]
            item["id"] = prev.get("id", item["id"])
            item["rating"] = prev.get("rating", item.get("rating"))
            item["reviewCount"] = prev.get("reviewCount", item.get("reviewCount", 0))
            if prev.get("description"):
                item["description"] = prev["description"]
        by_key[key] = item

    merged = list(by_key.values())
    merged.sort(key=lambda r: (int(r.get("month", 99)), r.get("dateText", ""), r.get("title", "")))
    return merged


def main() -> None:
    existing = load_existing_races()
    source_url = os.environ.get("RACE_SOURCE_URL", "").strip()
    scraped: list[dict[str, Any]] = []

    if source_url:
        try:
            scraped = fetch_remote_schedule(source_url)
            print(f"[INFO] Collected {len(scraped)} races from RACE_SOURCE_URL")
        except Exception as exc:
            print(f"[WARN] Failed to fetch remote schedule: {exc}")
    else:
        print("[INFO] RACE_SOURCE_URL is not set. Keeping existing data/races.json.")

    final_races = merge_races(existing, scraped)
    OUTPUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    payload = {
        "updatedAt": datetime.now(KST).isoformat(),
        "count": len(final_races),
        "races": final_races,
    }
    OUTPUT_PATH.write_text(
        json.dumps(payload, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"[INFO] Saved {len(final_races)} races to {OUTPUT_PATH}")


if __name__ == "__main__":
    main()
