# EDGEWARD

우주 끝까지 항해하는 게임의 프로토타입입니다. 검은 화면의 대사 프롤로그와 지구 이륙으로 시작해, 고정 지도 없이 진행 방향에 펼쳐지는 절차적 우주를 항해합니다. 행성 착륙·원주 탐험·채굴과 산소·연료·선체 제작은 유지하고, 미지 물질 엑시움으로 경계 드라이브를 만들어 우주 끝에 도달합니다.

## 현재 마일스톤 (M7)

- 검은 화면에 화자와 대사만 표시하는 프롤로그를 추가했습니다. Enter·Space·클릭·탭으로 한 줄씩 진행합니다.
- 프롤로그 직후 지구에서 우주선이 이륙하는 연출로 시작합니다.
- 고정 은하 지도와 워프를 시작 게임에서 제거하고, 플레이어 진행 방향 앞쪽을 결정론적 청크로 생성하는 연속 우주로 교체했습니다.
- 행성·항성계·별·소행성·운석·성운·성단·폐우주선·미지 우주물질을 절차적으로 배치합니다.
- 산소·연료·선체가 위험해지면 필요한 자원 화물을 전방에 생성하고, 엑시움 2개로 경계 드라이브를 제작해 최대 12,000 px/s로 우주 끝까지 항해합니다.
- `prototype-m7.zip` Actions 아티팩트로 배포합니다.

### 유지되는 M3 구조

- 드릴 채굴: 케르반의 얼음, 메티아의 메탄, 로카의 철광석을 행성별 자원 노드에서 캐면 `GameState`에 종류별 개수가 저장됩니다. PC는 F 키, 모바일은 오른쪽 채굴 버튼을 0.9초간 길게 누릅니다.
- 안정적인 노드: 행성 시드로 원주 전체에 9개를 배치하고 행성 ID와 노드 번호로 상태를 관리합니다. 이착륙 후에도 남은 개수와 다 캔 상태가 유지되며, 게임 오버 후 재시작하면 모두 초기화됩니다.
- 채굴 피드백: 가장 가까운 노드만 강조하고, 드릴·진동·파편·+1 문구와 왼쪽 위 자원 HUD로 수집 진행을 확인합니다. 노드는 이동 충돌을 만들지 않습니다.

## M4 산소·제작

- 산소는 최대 100에서 시작하며, 조작 가능한 표면 탐색 중에만 초당 0.6씩 감소합니다. 우주 비행·이착륙 전환·제작 패널 열림 중에는 감소하지 않고, 탑승 시 자동으로 회복되지 않습니다.
- 산소 30 이하에서 붉은 게이지와 작은 경고가 표시됩니다. 고갈 시 우주선 옆으로 구조되고 비상 산소 25와 보유 자원 절반(내림) 손실이 적용됩니다.
- 우주선 근처 또는 탑승 상태에서 C 키로 제작 패널을 열고, C/Esc로 닫습니다. 숫자 1·2·3·4 또는 마우스 클릭으로 제작할 수 있습니다.
- 레시피: 얼음 1개 → 산소 +40, 메탄 1개 → 연료 +15, 철광석 1개 → 선체 +12, 엑시움 2개 → 경계 드라이브. 최대치 초과 회복·재료 부족·드라이브 중복 제작은 허용하지 않습니다.
- 제작 패널은 자원·결과 아이콘, 변환 화살표, 현재/회복 예정/빈 구간의 미니 게이지를 카드로 표시하고, 재료 부족·가득 참 상태와 실제 회복량을 바로 확인할 수 있습니다.
- 산소·제작·구조 수치와 레시피는 `scripts/tuning.gd`에 모아두었습니다. 상태와 노드 보유 정보는 `GameState`가 장면 전환을 거쳐도 유지합니다.

## M7 연속 절차 우주와 경계 드라이브

- `scripts/procedural_universe.gd`는 2,200 px 청크를 사용합니다. 이동 방향 앞쪽 900 px을 중심으로 3×3 청크만 활성 상태로 유지하고, 멀어진 청크는 채굴·도킹 상태만 저장한 뒤 해제합니다. 같은 월드 시드와 좌표에서는 같은 천체가 같은 위치에 다시 생성됩니다.
- 청크 확률에 따라 항성계와 위성, 단독 항성, 성단, 성운, 소행성·자원 운석대, 표류 행성, 폐우주선, 엑시움 신호를 생성합니다. 시작 지역에는 지구와 케르반·메티아·로카, 첫 엑시움 신호를 배치해 기본 채굴과 제작 흐름을 익힙니다.
- 산소 30 이하·연료 22 이하·선체 28 이하에서 해당 자원이 없으면 진행 방향 520~860 px 앞의 겹치지 않는 위치에 긴급 구조 화물을 만듭니다. 우주 끝 항해에 필요한 엑시움이 2개 미만이면 같은 방식으로 엑시움 신호를 보정합니다. 연속 생성 간격은 10초입니다.
- 운석·구조 화물·엑시움 신호는 감속 후 F로 회수합니다. 엑시움을 발견하면 지구 통신이 끊기고, C 제작 패널의 4번 레시피로 엑시움 2개를 소비해 경계 드라이브를 만듭니다.
- 드라이브는 추진 가속도를 2,200, 속도 상한을 12,000 px/s로 올립니다. 900 px/s 이상에서는 경계 항해 모드가 되어 충돌·착륙 판정 대신 별빛 스트리크와 연속 청크 생성이 적용됩니다. 지구 거리 300,000 m에 도달하면 엔딩으로 이동합니다.
- 지구 통신은 거리와 엑시움 발견에 따라 `연결 → 지연 → 일방 수신 → 단절`로 바뀝니다. HUD에는 지구 거리·현재 속도·드라이브 진행도를 표시하며 항법 지도는 제공하지 않습니다.

### 유지되는 M2.7 구조

- 행성 원주 탐험: 행성 중심의 각도 `theta`와 표면 위 반지름 높이로 우주비행사를 관리합니다. 표면은 `center + dir(theta) * (R + h(theta))`로 그리는 고정 극좌표 구조입니다.
- 카메라 중심 이착륙: 행성의 scale·rotation·높이 샘플을 변형하지 않습니다. 착륙은 우주 카메라의 줌인과 회전, 이륙은 행성 카메라의 줌아웃과 회전으로 처리합니다. 장면 교체는 contact screen offset과 우주선 framing이 일치하는 순간에만 발생합니다.
- 투명 벽 없는 랩어라운드: x좌표 클램프와 맵 가장자리 정지를 제거했습니다. 왼쪽·오른쪽으로 한 바퀴 걸으면 착륙한 우주선 근처로 돌아옵니다. 랜드마크·결정·질감은 최단 각도 차이를 사용해 그립니다.
- 걷기와 점프: 접선 방향 속도는 `walk_speed / R` 각도 변화로 계산하고, 걸음 위상은 실제 이동한 호 거리로 전진합니다. 점프는 바깥쪽으로 나가고 중력은 행성 중심으로 당깁니다.
- 반투명 타원 얼룩 제거: 기존 blot 데이터와 우주·지면 그리기를 제거했습니다. 대신 지형선 아래에 붙는 작은 균열·조각·거품·돌·먼지 무늬만 사용합니다.
- 배경 정리: 일반 산 실루엣과 가로 줄무늬를 제거하고, 디더링을 적용한 부드러운 대기 셰이더를 사용합니다. 우주 외곽선은 기본 원형과 작은 높이 진폭을 유지합니다.
- 유지되는 조작: 기수 방향과 속도 분리, 초당 180도 회전 상한, 브레이크, 착륙 판정·손상량·대기 저항, 연료·선체 HUD, 조이스틱, 행성별 중력 차이. 노란 속도 화살표와 대체 표시는 없습니다.

다음 마일스톤에서 확장 예정(미구현): 기본 인벤토리, 적, 추가 업그레이드. 위기 상황의 긴급 자원 생성은 M7에 포함되어 있습니다.

## 다운로드

- **Actions 아티팩트**: [Actions 탭](https://github.com/woojik01/prototype/actions)의 최신 `Package EDGEWARD prototype` 실행에서 `prototype-m7.zip` 아티팩트를 내려받습니다. main 푸시할 때마다 자동 생성됩니다. 프로젝트 파일이 포함되고 `.git`과 `.godot` 캐시는 제외됩니다.
- **main 소스 zip**: [main.zip](https://github.com/woojik01/prototype/archive/refs/heads/main.zip)에서 받습니다. (GitHub 로그인 필요)

## 실행 방법

1. zip의 압축을 해제합니다. (`project.godot`이 최상위 폴더에 옵니다.)
2. Godot 4.8을 실행해 `project.godot` 파일을 엽니다.
3. 상단 재생 버튼을 눌러 실행합니다. (F5)

외부 에셋이나 플러그인 없이 도형·셰이더·코드로만 그린 절차적 그래픽을 사용합니다. 한글 UI는 OS의 한글 폰트를 사용하므로 폰트가 없는 환경에서는 글자가 깨질 수 있습니다.

## 조작법

### 프롤로그

| 구분 | 조작 |
| --- | --- |
| 대사 진행 | Enter·Space·마우스 클릭·화면 탭 |

### 우주 항해 (탑다운)

| 구분 | 조작 |
| --- | --- |
| PC 추진 | WASD 또는 방향키 |
| PC 브레이크 | Space 또는 Shift |
| PC 제작 | C 키 (숫자 1·2·3·4 또는 클릭으로 제작, Esc로 닫기) |
| PC 도킹·회수 | 폐우주선·운석·구조 화물·엑시움 근처에서 감속 후 F 키 |
| 모바일 추진 | 왼쪽 아래 가상 조이스틱 |
| 모바일 브레이크 | 오른쪽 "브레이크" 버튼 |
| 재시작 | R 키 또는 "다시 시작" 버튼 (엔딩에서는 문구 완료 후 R) |
| 착륙 전환 건너뛰기 | 전환 0.5초 후 터치·클릭 또는 Enter |

입력 방향으로 기수가 초당 최대 180도 회전하고 추진은 기수 방향으로만 나갑니다. 일반 최대 속도는 소프트 캡 460 px/s이고, 경계 드라이브 제작 후에는 12,000 px/s까지 가속합니다.

### 행성 원주 탐험

| 구분 | 조작 |
| --- | --- |
| PC 이동 | A/D 또는 왼쪽/오른쪽 방향키 |
| PC 점프 | Space 또는 W |
| PC 이륙 | E |
| PC 채굴 | 자원 노드 근처에서 F 키를 0.9초 길게 누르기 |
| PC 제작 | 우주선 근처에서 C 키 (숫자 1·2·3·4 또는 클릭, Esc로 닫기) |
| 모바일 제작 | 우주선 근처의 오른쪽 "제작" 버튼 |
| 모바일 이동 | 왼쪽 아래 가상 조이스틱 x축 |
| 모바일 점프 | 오른쪽 아래 "점프" 버튼 |
| 모바일 이륙 | 오른쪽 "이륙" 버튼 |
| 모바일 채굴 | 노드 근처에 나타난 오른쪽 "채굴" 버튼을 0.9초 누르기 |

화면 왼쪽·오른쪽 입력이 접선 방향 이동이 되며, 카메라가 우주비행사를 따라 회전해 우주비행사는 화면에서 항상 똑바로 섭니다. 맵의 왼쪽·오른쪽 벽은 없습니다.

채굴은 착지한 상태에서 가장 가까운 남은 노드 하나를 대상으로 합니다. 버튼을 놓으면 현재 자원 1개 분의 진행도는 유지되며, 범위를 벗어나면 초기화됩니다. 누른 동안 이동·점프하면 채굴이 취소됩니다. 노드 하나에서 자원 3개를 얻을 수 있으며, E는 항상 이륙 전용입니다. 모바일 조이스틱과 채굴 버튼은 서로 다른 터치로 동시에 사용할 수 있습니다.

## 행성

| 행성 | 표면·대기 | 랜드마크 |
| --- | --- | --- |
| 케르반 | 연한 얼음색 / 연하늘색 | 얼음 절벽, 얼음 기둥 군집, 얼어붙은 크레이터 |
| 메티아 | 연한 초록 / 연두색 | 분출구·가스 기둥, 결정 숲, 가스 웅덩이 |
| 로카 | 갈색·주황 / 주황 | 크레이터 가장자리, 바위 첨탑, 용암 균열 |

| 행성 | 채굴 자원 | 대표색 |
| --- | --- | --- |
| 케르반 | 얼음 (`ice`) | 진한 파랑 중심·흰 외곽선 |
| 메티아 | 메탄 (`methane`) | 연두색 |
| 로카 | 철광석 (`iron_ore`) | 주황색 |
| 미지 우주물질 | 엑시움 (`exium`) | 보라색 |

`scripts/resource_catalog.gd`가 자원 ID·표시 이름·색상을 정의하고, `scripts/planet_data.gd`가 기존 행성 데이터와 연결합니다. 왼쪽 위 HUD는 우주와 행성 장면 모두에서 네 자원 개수를 보여줍니다.

`scripts/planet_data.gd`는 256개 고정 높이 샘플, 랜드마크 각도, 작은 지면 질감을 보관합니다. `scripts/tuning.gd`의 기본값은 표면 반지름 **R=2000px**, 지형 진폭 **±55px**, 걷기 속도 **150px/s**, 점프 속도 **340px/s**입니다. 한 바퀴는 약 **83.8초**입니다. 착륙·이륙 전환은 각 **1.8초**, 착륙 바운스는 **0.2초**입니다.

## 착륙 판정

행성 중심 방향 접근 속도(radial closing speed)만 사용합니다.

| 접근 속도 (px/s) | 결과 |
| --- | --- |
| 150 이하 | 안전 착륙 (손상 없음) |
| 150 초과 ~ 260 이하 | 거친 착륙 (선체 -4 ~ -10) |
| 260 초과 ~ 400 이하 | 충돌 (선체 -12 ~ -28) |
| 400 초과 | 게임 오버 |

반지름 1.8배 안쪽의 대기 저항과 최대 0.25/s 감쇠는 유지됩니다. 전환 중 거리·접근 속도 숫자는 숨겨지고 복귀 후 실제 거리로 다시 표시됩니다.

## 테스트

Godot 4.8에서 다음을 실행합니다.

```bash
godot --headless --path . --import
godot --headless --path . --script res://tests/test_runner.gd
godot --headless --path . --script res://tests/mining_runner.gd
godot --headless --path . --script res://tests/scene_mining_runner.gd
godot --headless --path . --script res://tests/transition_runner.gd
godot --headless --path . --script res://tests/systems_runner.gd
godot --headless --path . --script res://tests/progression_runner.gd
godot --headless --path . --script res://tests/crafting_panel_runner.gd
godot --headless --path . --script res://tests/universe_runner.gd
godot --headless --path . --script res://tests/universe_systems_runner.gd
godot --headless --path . --script res://tests/galaxy_layout_runner.gd
godot --headless --path . --script res://tests/galaxy_systems_runner.gd
godot --headless --path . --script res://tests/warp_runner.gd
godot --headless --path . --script res://tests/story_runner.gd
godot --headless --path . --script res://tests/procedural_voyage_runner.gd
```

M7 `procedural_voyage_runner`는 여러 좌표의 시드 재현성과 천체 종류, 활성 청크 제한, 재방문 시 채굴 상태 유지, 위기 자원 생성, 프롤로그·지구 이륙·지도 미생성·엑시움 도킹·드라이브 제작·초고속 항해·우주 끝 엔딩을 확인합니다. 나머지 스위트는 기존 물리·채굴·제작·착륙과 레거시 고정 은하 코드의 회귀를 검사합니다. 시각 캡처와 실제 터치 기기 테스트는 표시·터치 환경을 별도로 사용해야 합니다.

## 프로젝트 구조

```
project.godot              Godot 프로젝트 설정
scenes/prologue.tscn        대사 전용 시작 장면
scenes/space_scene.tscn      지구 이륙·연속 우주 항해·착륙 전환
scenes/planet_scene.tscn     극좌표 행성 원주 탐험과 이륙 전환
scripts/tuning.gd            R, 진폭, 속도, 전환 시간, M7 항해·제작 수치
scripts/procedural_universe.gd 방향 기반 청크 생성·해제·위기 자원 보정
scripts/prologue.gd         검은 화면 대사 프롤로그
scripts/universe_generator.gd 레거시 고정 항성계 생성(회귀 테스트용)
scripts/galaxy_generator.gd 레거시 은하 좌표 생성(회귀 테스트용)
scripts/galaxy_map.gd 레거시 은하 지도(시작 게임에서는 생성하지 않음)
scripts/story_state.gd 스토리 단계·지구 통신·경계 드라이브 상태
scripts/story_panel.gd 수신 기록·선택·확인 모달 UI
scripts/ending_screen.gd 흰 화면 페이드·엔딩 문구·재시작 대기
scripts/warp_effect.gd 워프 streak·페이드 연출
scripts/celestial_body.gd    항성·행성·소행성·운석·성운·성단·엑시움 렌더링
scripts/ui_style.gd          공통 패널·버튼·글자 스타일
scripts/game_state.gd        Autoload: 상태·입력·장면 전환 데이터
scripts/crafting_panel.gd    제작 레시피 카드 패널과 마우스 입력
scripts/crafting_card.gd     레시피 카드·아이콘·미니 게이지 그리기
scripts/resource_icons.gd    자원 HUD와 카드가 공유하는 도형 아이콘
scripts/planet_data.gd       높이 샘플·랜드마크·지면 질감·행성 자원 연결
scripts/resource_catalog.gd  자원 ID·표시 이름·대표색
scripts/resource_node.gd     시드 기반 노드 배치·남은 개수·채굴 시각
scripts/mining_controller.gd 채굴 입력 판정·진행도·노드당 수집 로직
scripts/mining_effect.gd     드릴 파편과 배낭으로 날아가는 수집 효과
scripts/resource_hud.gd      우주·행성 공통 자원 개수 HUD
scripts/space_scene.gd       지구 이륙·방향 스트리밍·우주 물리·착륙 판정
scripts/planet_scene.gd      고정 극좌표 표면, 보행 카메라, 이륙
scripts/planet.gd            우주 축소판과 착륙 판정·대기 저항
scripts/astronaut.gd         각도·반지름 높이·반지름 속도 보행 물리
scripts/ship.gd              기수/속도 분리와 브레이크
scripts/planet_sky.gd        디더링 대기 셰이더
scripts/starfield.gd         별 배경
tests/test_runner.gd         헤드리스 로직 테스트
tests/mining_runner.gd       헤드리스 M3 채굴·상태 테스트
tests/scene_mining_runner.gd 헤드리스 M3 장면 통합 테스트
tests/transition_runner.gd   헤드리스 전환·framing 테스트
tests/systems_runner.gd      헤드리스 산소·제작·구조 테스트
tests/progression_runner.gd  헤드리스 자원 채굴·제작·행성 이동 통합 테스트
tests/crafting_panel_runner.gd 헤드리스 제작 카드 UI 테스트
tests/universe_runner.gd     헤드리스 M5 다중 시드 생성 규칙 테스트
tests/universe_systems_runner.gd 헤드리스 M5 천체 시스템 테스트
tests/galaxy_layout_runner.gd 100개 시드 은하 배치·최소 거리·연결성 테스트
tests/galaxy_systems_runner.gd 항성계별 천체 수·노드 배율·상태 유지 테스트
tests/warp_runner.gd           헤드리스 M5.5 워프·은하 지도 통합 테스트
tests/story_runner.gd          레거시 M6 스토리 회귀 테스트
tests/procedural_voyage_runner.gd M7 생성·위기 자원·프롤로그·드라이브·엔딩 통합 테스트
.github/workflows/package.yml  main 푸시 시 prototype-m7.zip 생성
```
