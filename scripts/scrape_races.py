#!/usr/bin/env python3
"""
국내 마라톤/트레일 러닝 대회 정보 자동 수집 스크립트
- 환경 변수 RACE_SOURCE_URL에 쉼표(,)로 여러 URL을 지정할 수 있습니다.
- 표(<table>) 기반 일정 페이지와 카드(<div>) 기반 일정 페이지를 모두 자동 파싱합니다.
- 수집된 데이터를 정규화하고 중복을 제거해 data/races.json으로 저장합니다.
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
    "서울": ["서울", "한강", "상암", "잠실", "여의도", "반포", "북한산", "불암산", "일자산"],
    "경기": ["경기", "수원", "성남", "용인", "고양", "부천", "안산", "화성", "남양주", "파주", "평택", "의정부", "하남", "광명", "김포", "구리", "양평", "여주", "가평", "포천", "동두천", "분당", "미사"],
    "인천": ["인천", "송도", "영종", "강화", "정서진"],
    "부산": ["부산", "해운대", "광안리", "다대포", "벡스코", "금정산"],
    "대구": ["대구"],
    "대전": ["대전"],
    "울산": ["울산"],
    "광주": ["광주"],
    "세종": ["세종"],
    "강원": ["강원", "춘천", "강릉", "속초", "원주", "평창", "홍천", "정선", "고성"],
    "충남": ["충남", "천안", "아산", "금산", "공주", "보령"],
    "충북": ["충북", "청주", "충주", "진천", "수안보"],
    "전북": ["전북", "전주", "정읍", "완주", "남원", "무주", "부안"],
    "전남": ["전남", "여수", "순천", "담양", "화순", "무안", "광양"],
    "경북": ["경북", "경주", "포항", "구미", "문경", "김천"],
    "경남": ["경남", "창원", "진주", "양산", "김해", "통영", "남해", "밀양"],
    "제주": ["제주", "서귀포"],
}

DISTANCE_PATTERN = re.compile(
    r"(풀코스|하프코스|울트라|구간마라톤|걷기|마니아|패밀리런|풀|하프|\d+(?:\.\d+)?\s*(?:km|k|m))",
    re.IGNORECASE,
)


def normalize_region(raw_region: str, title: str = "") -> str:
    combined = f"{raw_region} {title}"
    for standard, keywords in REGION_KEYWORDS.items():
        if any(kw in combined for kw in keywords):
            return standard
    cleaned = raw_region.strip()
    return cleaned[:2] if len(cleaned) >= 2 else "기타"


def split_title_and_distances(raw_title: str, explicit_dist: str = "") -> tuple[str, str]:
    if explicit_dist:
        return raw_title.strip(), normalize_distances(explicit_dist)

    matches = DISTANCE_PATTERN.findall(raw_title)
    if not matches:
        return raw_title.strip(), "미정"

    # 제목 끝부분에 붙은 종목 토큰 분리
    first_match = DISTANCE_PATTERN.search(raw_title)
    title_clean = raw_title
    if first_match and first_match.start() >= 2:
        candidate = raw_title[: first_match.start()].strip(" ·,-")
        if len(candidate) >= 2:
            title_clean = candidate

    unique_dists: list[str] = []
    for m in matches:
        norm = normalize_distances(m)
        if norm not in unique_dists:
            unique_dists.append(norm)
    return title_clean, ", ".join(unique_dists)


def normalize_distances(raw_dist: str) -> str:
    text = re.sub(r"\s+", " ", raw_dist).strip()
    text = text.replace("풀코스", "풀").replace("Full", "풀").replace("full", "풀")
    text = text.replace("하프코스", "하프").replace("Half", "하프").replace("half", "하프")
    text = text.replace(" · ", ", ").replace("·", ", ")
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


def parse_table_rows(soup: BeautifulSoup) -> list[dict[str, Any]]:
    results: list[dict[str, Any]] = []
    for row in soup.select("table tr"):
        cols = [c.get_text(" ", strip=True) for c in row.find_all(["td", "th"])]
        if len(cols) < 3:
            continue

        date_match = re.search(r"(\d{1,2})\s*[./월]\s*(\d{1,2})", cols[0])
        if not date_match:
            continue

        month, day = int(date_match.group(1)), int(date_match.group(2))
        if not (1 <= month <= 12 and 1 <= day <= 31):
            continue

        raw_title = cols[1].strip()
        if len(raw_title) < 2:
            continue

        # 4열 표: [날짜, 대회명(+종목), 지역/장소, 접수/연락처] 또는 [날짜, 대회명, 종목, 지역]
        col2 = cols[2].strip() if len(cols) > 2 else ""
        col3 = cols[3].strip() if len(cols) > 3 else ""

        if any(k in col2.lower() for k in ("km", "풀", "하프")) and col3:
            title, distances = split_title_and_distances(raw_title, col2)
            region = normalize_region(col3, title)
        else:
            title, distances = split_title_and_distances(raw_title)
            region = normalize_region(col2, title)

        link_tag = row.find("a", href=True)
        race_url = link_tag["href"].strip() if link_tag else ""
        if not race_url.startswith("http"):
            race_url = ""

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


def parse_card_blocks(soup: BeautifulSoup) -> list[dict[str, Any]]:
    """표(<table>)가 아닌 카드/리스트 형태의 일정 페이지 파싱"""
    results: list[dict[str, Any]] = []
    lines = [line.strip() for line in soup.get_text("\n").splitlines() if line.strip()]

    i = 0
    while i < len(lines):
        date_match = re.match(r"^(\d{1,2})월\s*(\d{1,2})일$", lines[i])
        if not date_match:
            i += 1
            continue

        month, day = int(date_match.group(1)), int(date_match.group(2))
        block = lines[i + 1 : i + 10]
        region = "기타"
        title = ""
        dists: list[str] = []

        for line in block:
            if re.match(r"^\d{1,2}월\s*\d{1,2}일$", line):
                break
            if "|" in line and any(k in line for k in ("집결", "202", "시", "군", "구", "광장", "공원")):
                region = normalize_region(line.split("|")[0], line)
                continue
            if DISTANCE_PATTERN.fullmatch(line.strip()):
                norm = normalize_distances(line)
                if norm not in dists:
                    dists.append(norm)
                continue
            if not title and len(line) >= 3 and line not in ("접수중", "접수마감", "접수전", "마감 임박") and not line.startswith("("):
                title = line

        if title:
            results.append(
                {
                    "id": make_race_id(month, title),
                    "title": title,
                    "month": month,
                    "dateText": f"{month}월 {day}일",
                    "distances": ", ".join(dists) if dists else "미정",
                    "region": region,
                    "rating": None,
                    "reviewCount": 0,
                    "description": f"{month}월 {day}일 {region} 지역에서 열리는 러닝 대회입니다.",
                    "url": "",
                }
            )
        i += 1
    return results


def fetch_remote_schedule(source_url: str) -> list[dict[str, Any]]:
    headers = {"User-Agent": "RunningInfoBot/1.0"}
    resp = requests.get(source_url, headers=headers, timeout=15)
    resp.raise_for_status()

    if resp.encoding is None or resp.encoding.lower() == "iso-8859-1":
        resp.encoding = resp.apparent_encoding or "utf-8"

    soup = BeautifulSoup(resp.text, "html.parser")
    rows = parse_table_rows(soup)
    if rows:
        return rows
    return parse_card_blocks(soup)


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
            if prev.get("url") and not item.get("url"):
                item["url"] = prev["url"]
        by_key[key] = item

    merged = list(by_key.values())
    merged.sort(key=lambda r: (int(r.get("month", 99)), r.get("dateText", ""), r.get("title", "")))
    return merged


def main() -> None:
    existing = load_existing_races()
    raw_urls = os.environ.get("RACE_SOURCE_URL", "").strip()
    urls = [u.strip() for u in raw_urls.split(",") if u.strip()]
    scraped_all: list[dict[str, Any]] = []

    if not urls:
        print("[INFO] RACE_SOURCE_URL is not set. Keeping existing data/races.json.")
    else:
        for url in urls:
            try:
                items = fetch_remote_schedule(url)
                print(f"[INFO] Collected {len(items)} races from {url}")
                scraped_all.extend(items)
            except Exception as exc:
                print(f"[WARN] Failed to fetch {url}: {exc}")

    final_races = merge_races(existing, scraped_all)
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
