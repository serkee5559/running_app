#!/usr/bin/env python3
"""
국내 마라톤/트레일 러닝 대회 정보 및 공식 홈페이지 URL 자동 수집 스크립트
- 환경 변수 RACE_SOURCE_URL에 쉼표(,)로 여러 일정 페이지 URL을 지정할 수 있습니다.
- 환경 변수 RACE_RATING_URL로 대회 평가 페이지 URL을 지정하면 실제 평점도 함께 수집합니다.
- 표(<table>) 및 카드(<div>) 레이아웃을 파싱하고, 필요 시 상세 페이지에서 공식 홈페이지 URL을 추출합니다.
"""

from __future__ import annotations

import hashlib
import json
import os
import re
import time
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any
from urllib.parse import urljoin, urlparse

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

URL_IN_TEXT_PATTERN = re.compile(r"https?://[^\s<>\"')]+", re.IGNORECASE)

IGNORED_EXTERNAL_DOMAINS = (
    "youtube.com",
    "youtu.be",
    "instagram.com",
    "facebook.com",
    "twitter.com",
    "x.com",
    "kakao.com",
    "pf.kakao.com",
    "google.com",
    "googletagmanager.com",
    "apple.com",
    "play.google.com",
    "generatepress.com",
)


def normalize_region(raw_region: str, title: str = "") -> str:
    combined = f"{raw_region} {title}"
    for standard, keywords in REGION_KEYWORDS.items():
        if any(kw in combined for kw in keywords):
            return standard
    cleaned = raw_region.strip()
    return cleaned[:2] if len(cleaned) >= 2 else "기타"


def normalize_distances(raw_dist: str) -> str:
    text = re.sub(r"\s+", " ", raw_dist).strip()
    text = text.replace("풀코스", "풀").replace("Full", "풀").replace("full", "풀")
    text = text.replace("하프코스", "하프").replace("Half", "하프").replace("half", "하프")
    text = text.replace(" · ", ", ").replace("·", ", ")
    return text or "미정"


def split_title_and_distances(raw_title: str, explicit_dist: str = "") -> tuple[str, str]:
    if explicit_dist:
        return raw_title.strip(), normalize_distances(explicit_dist)

    matches = DISTANCE_PATTERN.findall(raw_title)
    if not matches:
        return raw_title.strip(), "미정"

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


def make_race_id(month: int, title: str) -> str:
    normalized = re.sub(r"[^가-힣a-zA-Z0-9]", "", title).lower()
    digest = hashlib.sha1(f"{month}:{normalized}".encode("utf-8")).hexdigest()[:8]
    return f"m{month}_{digest}"


def is_valid_official_url(candidate: str, source_host: str) -> bool:
    if not candidate.startswith("http"):
        return False
    host = urlparse(candidate).netloc.lower()
    if not host or source_host in host:
        return False
    return not any(bad in host for bad in IGNORED_EXTERNAL_DOMAINS)


def extract_official_url_from_detail(detail_url: str, source_host: str) -> str:
    """상세 페이지 내부에서 공식 홈페이지 외부 링크를 추출합니다."""
    try:
        resp = requests.get(
            detail_url,
            headers={"User-Agent": "RunningInfoBot/1.0"},
            timeout=8,
            allow_redirects=True,
        )
        resp.raise_for_status()
        if is_valid_official_url(resp.url, source_host):
            return resp.url
        if resp.encoding is None or resp.encoding.lower() == "iso-8859-1":
            resp.encoding = resp.apparent_encoding or "utf-8"

        soup = BeautifulSoup(resp.text, "html.parser")
        # 1순위: 링크 텍스트나 주변에 '홈페이지', '공식', '신청' 키워드가 있는 외부 링크
        for a in soup.find_all("a", href=True):
            href = urljoin(detail_url, a["href"].strip())
            if not is_valid_official_url(href, source_host):
                continue
            label = a.get_text(" ", strip=True)
            if any(k in label for k in ("홈페이지", "공식", "신청", "접수", "바로가기")):
                return href

        # 2순위: 본문 내 일반 외부 링크
        for a in soup.find_all("a", href=True):
            href = urljoin(detail_url, a["href"].strip())
            if is_valid_official_url(href, source_host):
                return href
    except Exception:
        pass
    return ""


def load_existing_races() -> list[dict[str, Any]]:
    if not OUTPUT_PATH.exists():
        return []
    try:
        data = json.loads(OUTPUT_PATH.read_text(encoding="utf-8"))
        return data.get("races", [])
    except Exception:
        return []


def parse_table_rows(
    soup: BeautifulSoup,
    base_url: str,
    detail_budget: list[int],
) -> list[dict[str, Any]]:
    results: list[dict[str, Any]] = []
    source_host = urlparse(base_url).netloc.lower()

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

        col2 = cols[2].strip() if len(cols) > 2 else ""
        col3 = cols[3].strip() if len(cols) > 3 else ""

        if any(k in col2.lower() for k in ("km", "풀", "하프")) and col3:
            title, distances = split_title_and_distances(raw_title, col2)
            region = normalize_region(col3, title)
        else:
            title, distances = split_title_and_distances(raw_title)
            region = normalize_region(col2, title)

        official_url = ""
        detail_url = ""

        # 행 내부 <a> 태그 검사
        for a in row.find_all("a", href=True):
            href = urljoin(base_url, a["href"].strip())
            if is_valid_official_url(href, source_host):
                official_url = href
                break
            if href.startswith("http") and source_host in urlparse(href).netloc.lower():
                detail_url = href

        # 텍스트로 적힌 URL 검사 (예: http://www.sakamarathon.com/)
        if not official_url:
            for cell_text in cols:
                m = URL_IN_TEXT_PATTERN.search(cell_text)
                if m and is_valid_official_url(m.group(0), source_host):
                    official_url = m.group(0).rstrip(".,)")
                    break

        # 상세 페이지 링크만 있는 경우 제한된 횟수 내에서 공식 홈페이지 URL 추출
        if not official_url and detail_url and detail_budget[0] > 0:
            detail_budget[0] -= 1
            time.sleep(0.15)
            official_url = extract_official_url_from_detail(detail_url, source_host)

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
                "url": official_url,
            }
        )
    return results


def parse_card_blocks(
    soup: BeautifulSoup,
    base_url: str,
    detail_budget: list[int],
) -> list[dict[str, Any]]:
    """표(<table>)가 아닌 카드/리스트 형태의 일정 페이지 파싱"""
    results: list[dict[str, Any]] = []
    source_host = urlparse(base_url).netloc.lower()

    # 상세 링크 목록 [(텍스트, URL)]
    anchor_links: list[tuple[str, str]] = []
    for a in soup.find_all("a", href=True):
        txt = a.get_text(" ", strip=True)
        if len(txt) >= 3:
            anchor_links.append((txt, urljoin(base_url, a["href"].strip())))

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
            official_url = ""
            matched_href = ""
            for txt, href in anchor_links:
                if title in txt:
                    matched_href = href
                    break
            if matched_href:
                if is_valid_official_url(matched_href, source_host):
                    official_url = matched_href
                elif detail_budget[0] > 0:
                    detail_budget[0] -= 1
                    time.sleep(0.15)
                    official_url = extract_official_url_from_detail(matched_href, source_host)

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
                    "url": official_url,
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
    detail_budget = [120]  # 실행 시간 보호를 위해 소스당 상세 페이지 최대 40건 조회
    rows = parse_table_rows(soup, source_url, detail_budget)
    if rows:
        return rows
    return parse_card_blocks(soup, source_url, detail_budget)


def merge_races(
    existing: list[dict[str, Any]], scraped: list[dict[str, Any]]
) -> list[dict[str, Any]]:
    by_key: dict[str, dict[str, Any]] = {}

    for item in existing:
        clean_title = re.sub(r"\s+", "", item.get("title", ""))
        key = f"{item.get('month')}_{clean_title}"
        by_key[key] = item

    for item in scraped:
        clean_title = re.sub(r"\s+", "", item.get("title", ""))
        key = f"{item.get('month')}_{clean_title}"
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


def normalize_title_key(title: str) -> str:
    cleaned = re.sub(r"20\d{2}|제\d+회", "", title)
    return re.sub(r"[^가-힣a-zA-Z0-9]", "", cleaned).lower()


def fetch_remote_ratings(rating_url: str) -> dict[str, tuple[float, int]]:
    headers = {"User-Agent": "RunningInfoBot/1.0"}
    resp = requests.get(rating_url, headers=headers, timeout=15)
    resp.raise_for_status()
    if resp.encoding is None or resp.encoding.lower() == "iso-8859-1":
        resp.encoding = resp.apparent_encoding or "utf-8"

    soup = BeautifulSoup(resp.text, "html.parser")
    ratings: dict[str, tuple[float, int]] = {}
    for row in soup.select("table tr"):
        cols = [c.get_text(" ", strip=True) for c in row.find_all(["td", "th"])]
        if len(cols) < 4:
            continue
        title = cols[1].strip()
        if len(title) < 2:
            continue
        try:
            score = float(re.sub(r"[^0-9.]", "", cols[2]) or 0)
            count = int(re.sub(r"[^0-9]", "", cols[3]) or 0)
        except ValueError:
            continue
        if count <= 0 or score <= 0:
            continue
        if score > 5.0:
            score = round(score / 2.0, 2)
        ratings[normalize_title_key(title)] = (round(score, 1), count)
    return ratings


def apply_ratings(races: list[dict[str, Any]], ratings: dict[str, tuple[float, int]]) -> None:
    if not ratings:
        return
    for race in races:
        key = normalize_title_key(race.get("title", ""))
        if key in ratings:
            score, count = ratings[key]
            race["rating"] = score
            race["reviewCount"] = count
        else:
            for r_key, (score, count) in ratings.items():
                if key and (key in r_key or r_key in key):
                    race["rating"] = score
                    race["reviewCount"] = count
                    break



SEARCH_IGNORED_DOMAINS = IGNORED_EXTERNAL_DOMAINS + (
    "marathon.pe.kr",
    "marathongo.co.kr",
    "runningwikii.com",
    "kormarathon.com",
    "everytrail.co.kr",
    "runneron.com",
    "namu.wiki",
    "wikipedia.org",
    "duckduckgo.com",
)


def is_good_search_result(url: str) -> bool:
    if not url.startswith("http"):
        return False
    host = urlparse(url).netloc.lower()
    if not host:
        return False
    return not any(bad in host for bad in SEARCH_IGNORED_DOMAINS)


def search_official_url_google_cse(query: str, api_key: str, cx: str) -> str:
    try:
        resp = requests.get(
            "https://www.googleapis.com/customsearch/v1",
            params={"key": api_key, "cx": cx, "q": query, "num": 5},
            timeout=10,
        )
        resp.raise_for_status()
        for item in resp.json().get("items", []):
            link = item.get("link", "")
            if is_good_search_result(link):
                return link
    except Exception:
        pass
    return ""


def search_official_url_naver(query: str, client_id: str, client_secret: str) -> str:
    try:
        resp = requests.get(
            "https://openapi.naver.com/v1/search/webkr.json",
            headers={
                "X-Naver-Client-Id": client_id,
                "X-Naver-Client-Secret": client_secret,
            },
            params={"query": query, "display": 5},
            timeout=10,
        )
        resp.raise_for_status()
        for item in resp.json().get("items", []):
            link = item.get("link", "")
            if is_good_search_result(link):
                return link
    except Exception:
        pass
    return ""


def search_official_url_ddg(query: str) -> str:
    try:
        resp = requests.post(
            "https://html.duckduckgo.com/html/",
            data={"q": query},
            headers={"User-Agent": "Mozilla/5.0 (compatible; RunningInfoBot/1.0)"},
            timeout=10,
        )
        resp.raise_for_status()
        soup = BeautifulSoup(resp.text, "html.parser")
        for a in soup.select("a.result__a"):
            href = a.get("href", "").strip()
            if "uddg=" in href:
                from urllib.parse import parse_qs, unquote
                qs = parse_qs(urlparse(href).query)
                if "uddg" in qs and qs["uddg"]:
                    href = unquote(qs["uddg"][0])
            if is_good_search_result(href):
                return href
    except Exception:
        pass
    return ""


def fill_missing_urls_via_search(races: list[dict[str, Any]], max_lookups: int = 20) -> int:
    google_key = os.environ.get("GOOGLE_CSE_API_KEY", "").strip()
    google_cx = os.environ.get("GOOGLE_CSE_CX", "").strip()
    naver_id = os.environ.get("NAVER_CLIENT_ID", "").strip()
    naver_secret = os.environ.get("NAVER_CLIENT_SECRET", "").strip()

    filled = 0
    attempts = 0
    for race in races:
        if race.get("url", "").strip():
            continue
        if attempts >= max_lookups:
            break
        attempts += 1

        title = race.get("title", "").strip()
        if not title:
            continue
        query = f"{title} 마라톤 공식 홈페이지"

        found = ""
        if google_key and google_cx:
            found = search_official_url_google_cse(query, google_key, google_cx)
        elif naver_id and naver_secret:
            found = search_official_url_naver(query, naver_id, naver_secret)
        else:
            found = search_official_url_ddg(query)

        if found:
            race["url"] = found
            filled += 1
        time.sleep(0.8)

    return filled



def upload_to_firestore(races: list[dict[str, Any]]) -> None:
    sa_raw = os.environ.get("FIREBASE_SERVICE_ACCOUNT_JSON", "").strip()
    if not sa_raw:
        print("[INFO] FIREBASE_SERVICE_ACCOUNT_JSON is not set. Skipping Firestore upload.")
        return

    try:
        import firebase_admin
        from firebase_admin import credentials, firestore

        sa_info = json.loads(sa_raw)
        if not firebase_admin._apps:
            cred = credentials.Certificate(sa_info)
            firebase_admin.initialize_app(cred)

        db = firestore.client()
        collection = db.collection("races")
        now_iso = datetime.now(KST).isoformat()

        batch = db.batch()
        count = 0
        for race in races:
            doc_id = race.get("id") or make_race_id(int(race.get("month", 1)), race.get("title", ""))
            doc_ref = collection.document(doc_id)
            batch.set(
                doc_ref,
                {
                    "id": doc_id,
                    "title": race.get("title", ""),
                    "month": int(race.get("month", 1)),
                    "dateText": race.get("dateText", ""),
                    "distances": race.get("distances", ""),
                    "region": race.get("region", "기타"),
                    "description": race.get("description", ""),
                    "url": race.get("url", ""),
                    "updatedAt": now_iso,
                },
                merge=True,
            )
            count += 1
            if count % 400 == 0:
                batch.commit()
                batch = db.batch()

        if count % 400 != 0:
            batch.commit()
        print(f"[INFO] Uploaded {count} races to Firebase Firestore (races collection)")
    except Exception as exc:
        print(f"[WARN] Failed to upload to Firestore: {exc}")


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
                with_url = sum(1 for x in items if x.get("url"))
                print(f"[INFO] Collected {len(items)} races ({with_url} with official URL) from {url}")
                scraped_all.extend(items)
            except Exception as exc:
                print(f"[WARN] Failed to fetch {url}: {exc}")

    final_races = merge_races(existing, scraped_all)

    filled_count = fill_missing_urls_via_search(final_races, max_lookups=20)
    if filled_count > 0:
        print(f"[INFO] Filled {filled_count} missing official URLs via search")

    rating_url = os.environ.get("RACE_RATING_URL", "").strip()
    if rating_url:
        try:
            rating_map = fetch_remote_ratings(rating_url)
            apply_ratings(final_races, rating_map)
            print(f"[INFO] Applied {len(rating_map)} real race ratings from RACE_RATING_URL")
        except Exception as exc:
            print(f"[WARN] Failed to fetch RACE_RATING_URL: {exc}")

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
    upload_to_firestore(final_races)


if __name__ == "__main__":
    main()
