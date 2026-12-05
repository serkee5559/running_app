# 러닝정보 (Running Info) — Flutter Android & iOS 앱

스크린샷 기반의 5가지 러닝 유틸리티 기능을 Android와 iOS에서 모두 실행할 수 있도록 구현한 Flutter 프로젝트입니다.

## 주요 기능
1. **페이스 계산기** (`5km`, `10km`, `하프`, `풀코스`, `etc.`): 자동계산 프리셋, 수동 시간 입력, 최근 계산 기록 저장(로컬)
2. **트랙/인터벌** (`1rap`, `거리/시간`, `페이스`): 400m 랩타임, 총 거리/시간, 목표 페이스 기준 환산
3. **VO2Max**: Jack Daniels & Gilbert 러닝 공식 기반 VO2Max 및 종목별(1.5km ~ 풀코스) 예상 기록 계산
4. **트레드밀&러닝머신**: 터치 가능한 7-세그먼트 LED 속도계 + 슬라이더로 시속(km/h)별 구간 예상 기록 실시간 확인
5. **대회정보**: 월별 마라톤/트레일 대회 목록, 지역/정렬 필터, 즐겨찾기(`나의 대회`), 내 평점 저장

## 실행 방법 (Android & iOS)

프로젝트 폴더(`/Users/serkeekang/Desktop/work/running_app`)에서 아래 명령어를 순서대로 실행해 주세요.

```bash
# 1. Android / iOS 네이티브 프로젝트 폴더 생성 (기존 lib/, pubspec.yaml 유지)
flutter create . --platforms=android,ios

# 2. 패키지 설치
flutter pub get

# 3. 단위 테스트 실행
flutter test

# 4. 앱 실행 (연결된 iOS 시뮬레이터 또는 Android 에뮬레이터/기기)
flutter run
```
