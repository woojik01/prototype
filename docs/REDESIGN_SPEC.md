# EDGEWARD 리디자인 기획서 — 강제 퀘스트 체인에서 개방형 우주 탐험으로

- 문서 성격: 구현 전 확정용 상세 기획서 (산출물 1). 이 문서에는 코드 변경이 포함되지 않는다.
- 근거: `main` (커밋 `6e1c602`) 실제 코드 정독. 모든 파일·함수 인용은 이 커밋 기준이다.
- 범위: 게임 구조·시스템·데이터·UI·파일 단위 작업 목록. 사운드는 범위에서 제외한다.
- 미확정 표기: `프롤로그: 요청자 작성 예정`, `Past: 미정(요청자 지정 여백)`.

---

## 0. 결정 요약

| 항목 | 현재 | 리디자인 |
| --- | --- | --- |
| 진행 구조 | 아르고 조사 → 해독기 제작 → 엑시움 회수 → 관문 3회 통과의 필수 순서 | 항해 → 발견 → 제작/개선 → 더 멀리의 개방형 코어 루프 |
| 방향 유도 | HUD "다음 목표" + 목표 방향 화살표 | 환경 단서만 (별 밀도, 경계 중력/물리 이상, 계기 이상) |
| 온보딩 | 목표 순서로 강제되는 튜토리얼 | 기본 조작 최소 안내 + 환경 학습 |
| 제작 | 고정 5레시피 상시 노출, 선행 조건 잠금 | 지식(발견) 기반 레시피, 조각을 모아야 해금 |
| 생존 | 산소 0.6/s, 구조 시 선체 -10 누적 + 자원 50% 손실 | 페널티 완화, 복구 용이 (7장 수치표) |
| 저장 | **없음** (텔레메트리 JSONL만 존재) | 위치·자원·제작 진척 자동 저장 + 이어하기 |
| 최종 목표 | 관문 3회 통과 + 지구 거리 300,000 | 우주 끝 너머 도달 (환경 단서로만 유도) |
| 화면 전환 | 우주 ↔ 행성 씬 교체 (카메라 핸드오프) | 유지 (0.1 참조) |

### 0.1 "연속 항해"의 해석 (확정: 2026-12-29 요청자 승인)

요청서에 "로드/장면 전환 없이 하나의 연속된 우주 항해"와 "장면 전환 시스템 유지"가 함께 있다. 두 문장을 모두 만족시키는 해석을 다음과 같이 확정한다.

- **확정안(승인됨)**: 연속성은 *월드 연속성*으로 정의한다. 하나의 월드 시드·하나의 인벤토리·하나의 진행 상태가 행성 착륙과 이륙을 거쳐 끊기지 않고, 전환은 현재 구현된 카메라 핸드오프(`_start_transition` / `_start_return_transition`)로 **로딩 화면·암전·재생성 없이** 이어진다. 씬 노드는 교체되지만 플레이어가 보는 것은 연속된 한 장면이다.
- **대안(2차 과제)**: `planet_scene.gd`(950줄) 표면 렌더링을 `space_scene.gd` 내 서브뷰로 이관해 단일 씬으로 만든다. 이관 비용이 크고 M8.2에서 막 고친 겹침·카메라 회귀를 다시 열 위험이 있어 1차 범위에서 제외한다.

요청자가 이 해석을 승인했고(2026-12-29), 대안은 2차 과제로 남긴다.

---

## 1. 현행 진단 (코드 근거)

### 1.1 강제 퀘스트 체인

`scripts/game_state.gd`에 5단계 필수 순서가 하드코딩되어 있다.

- `unmet_requirements()` (`game_state.gd:295`)가 `아르고 조사 / 행성 착륙 / 표면 채굴 / 신호 해독기`를 순서대로 검사한다.
- `can_recover_exium()` (`game_state.gd:290`)이 위 목록이 비었을 때만 참이다. `_collect_resource_body()` (`space_scene.gd:1267`)가 이 값이 거짓이면 엑시움 회수를 거부하고 "암호화된 신호" 창을 띄운다 → 즉시 회수 우회가 코드로 차단되어 있다.
- `crafting_unavailable_reason()` (`game_state.gd:858`)이 해독기 레시피에 "아르고 조사 필요", 드라이브 레시피에 미충족 조건 첫 항목을 붙인다.
- `_would_spend_critical_reserve()` (`game_state.gd:886`)가 진행 필수 재료를 회복 제작에 쓰지 못하게 막는다.
- `argo_salvage_amount()` (`game_state.gd:224`)가 막혔을 때만 철광석을 보충한다 → 막힘 자체를 전제로 한 설계.

### 1.2 "다음 목표" HUD와 목표 마커

- `next_objective()` (`game_state.gd:317`)가 상태를 훑어 다음 행동 한 줄을 만들고, `hud.gd:158`이 `다음 목표 · ...`로 상시 표시한다.
- `current_blocker_text()` (`game_state.gd:369`)가 `미충족 · ...`를 상시 표시한다 (`hud.gd:169`).
- `next_objective_kind()` (`game_state.gd:348`) → `_compute_objective_marker()` (`space_scene.gd:850`) → `hud._draw_objective_indicators()` (`hud.gd:271`)가 화면 가장자리 방향 화살표를 그린다. 요청서가 금지한 UI 목적지 마커에 해당한다.
- `hud._draw_voyage_status()` (`hud.gd:154`)가 `관문 n/3`, `지구 거리`, `다음 관문 거리·항로 이탈`까지 노출한다.

### 1.3 강제 온보딩

- 이륙 직후 `_update_earth_launch()` (`space_scene.gd:1634`)가 "가까운 행성에 착륙해 보세요"를 띄운다.
- 첫 착륙 시 `planet_scene.gd:320` 부근이 "산소는 표면을 걸어 다니는 동안만 소모됩니다"를 띄운다.
- 아르고 조사 창(`_investigate_argo`, `space_scene.gd:1228`)이 해독기 설계도와 다음 단계를 지시한다.
- 제작 패널 상단 `_objective_text()` (`crafting_panel.gd:147`)도 같은 목표/미충족 문구를 반복한다.
- 대사 프롤로그: `scripts/prologue.gd`의 `LINES` 10행(약 60~90초)이 오프닝을 설명하고, `project.godot`의 `run/main_scene`이 `res://scenes/prologue.tscn`이다.

### 1.4 최종 목표와 관문

- 엔딩 조건은 `_process()` (`space_scene.gd`, `Phase.PLAYING` 분기)에서 `drive_active` + `max_distance_from_earth >= UNIVERSE_EDGE_DISTANCE` + `nav_gates_cleared >= NAV_GATE_MIN_CLEARED(3)`.
- `begin_edge_crossing()` (`game_state.gd:163`)이 관문 3회를 다시 검사한다.
- 관문 페널티: 이탈 시 `NAV_GATE_MISS_FUEL 7`, `NAV_GATE_MISS_HULL 6`, 속도 ×0.45, 누적 시 게임 오버 (`_update_high_speed`, `space_scene.gd:924`).
- `Tuning.NAV_GATE_FIRST_DISTANCE 8000`, `NAV_GATE_SPACING 16500`, `NAV_GATE_CAPTURE_RADIUS 620`.

### 1.5 저장 부재

`user://`에 쓰는 코드는 `scripts/telemetry.gd`(opt-in JSONL)뿐이다. 위치·자원·제작 진척을 저장하거나 복원하는 경로가 없고, `GameState._ready()` (`game_state.gd:85`)는 항상 `generate_procedural_universe()` + `reset_progress()`로 새 우주를 만든다. 또한 `Tuning.UNIVERSE_SEED`가 0이면 `procedural_universe.initialize()`가 시드를 무작위화하므로(`procedural_universe.gd:33`), 저장 시 **사용된 시드**를 반드시 기록해야 재현된다.

### 1.6 재사용 자산 (그대로 살릴 것)

| 자산 | 위치 | 판단 |
| --- | --- | --- |
| 청크 스트리밍 우주 | `procedural_universe.gd` (2,200px 청크, 3×3 활성, 시드 재현) | 유지. 밀도 변조만 추가 |
| 채굴 | `mining_controller.gd`, `resource_node.gd`(노드당 3개, 시드 각도) | 유지 |
| 원주 행성 탐험 | `planet_scene.gd`, `astronaut.gd`, `planet_data.gd`(256 높이 샘플) | 유지 |
| 착륙·이륙 연출 | `_start_transition`, `_start_return_transition`, `Tuning.TRANSITION_DURATION 1.8` | 유지 |
| 행성 3종·자원 4종 | 케르반(얼음)·메티아(메탄)·로카(철광석)·엑시움 | 유지 |
| 조작 | `ship.gd`(기수/속도 분리), `virtual_joystick.gd`, `camera_rig.gd`(속도 비례 줌·안전영역) | 유지 |
| 제작 UI 골격 | `crafting_panel.gd`, `crafting_card.gd`(카드·아이콘·미니 게이지) | 유지, 목록 규칙만 변경 |
| 스타일 규칙 | `ui_style.gd`(글자 단계, 반경 14, 보라색은 미지 물질·경계 전용) | 유지. 환경 단서 색 규칙으로 승격 |

---

## 2. 리디자인 코어 루프

```
        ┌──────────────────────────────────────────┐
        │                                          │
   항해(환경 단서를 읽는다)                        │
        │                                          │
        ▼                                          │
   발견(행성·잔해·신호·지식 조각)  ──►  제작/개선 ─┘
        │                                (지식이 있어야 가능)
        ▼
   더 멀리로 (밀도가 낮아지고 이상이 강해지는 방향)
        │
        ▼
   우주 끝 너머 (엔딩)
```

- 순서 강제 없음. 어느 단계도 다른 단계의 선행 조건이 아니다.
- 유일한 "진행" 변수는 **지구로부터의 거리**와 **지식·장비 수준**이다.
- 목표를 알려주는 UI는 존재하지 않는다. 플레이어는 밀도가 줄고 이상이 늘어나는 방향을 스스로 읽는다.

### 2.1 거리 대역(존) 정의

지구는 `procedural_universe._create_starting_region()`에서 `Vector2.ZERO`에 고정되어 있고, 선수 방향 스트리밍은 지구 기준 방사 거리와 자연스럽게 맞물린다. 존은 `d = |ship.position|`만으로 결정된다.

| 존 | 거리 d (px) | 별 밀도 | 별의 성질 | 중력/물리 이상 | 자원 |
| --- | --- | --- | --- | --- | --- |
| 정착권 | 0 ~ 12,000 | 1.00 | 황색~백색 항성, 성단·성운 흔함 | 없음 | 얼음·메탄·철광석 풍부, 엑시움 희귀 |
| 외곽 성계 | 12,000 ~ 60,000 | 1.00 → 0.60 (24,000에서 ≈0.94) | 항성 수 감소, 소행성대 증가 | 없음 | 3종 고르게, 엑시움 증가 |
| 경계 전조 | 60,000 ~ 150,000 | 0.60 → 0.30 | 청색 편이, 성단 밀도 급감 | 약함 (가속 10~25 px/s²) + 조향 −6~11% | 엑시움 우세, 철광석 감소 |
| 심연 | 150,000 ~ 300,000 | 0.30 → 0.08 | 항성 거의 없음, 배경 보랏빛 | 강함 (가속 25~55 px/s², 조향 최대 −18%) | 엑시움·미지 물질만 |
| 끝단 | 300,000 ~ 312,000+ | 0.08 → 0.05 | 별 소멸, 배경 완전 검정 | 최대 | 없음 (회항 압박) |

`UNIVERSE_EDGE_DISTANCE`(300,000)는 유지한다. 근거: M8에서 4,500 px/s 상한으로 약 60초 이상의 조향 구간이 나오도록 이미 조정된 값이다(`tuning.gd` 주석). 거리 값을 바꾸면 그 조정이 무효가 된다.

---

## 3. 제거 / 유지 / 추가 시스템 목록

### 3.1 제거

| # | 대상 | 근거 위치 | 처리 |
| --- | --- | --- | --- |
| R-1 | 강제 퀘스트 체인 상태·판정 | `game_state.gd:290,295,308,317,348,369` | 함수 삭제. 호출부(아래 표) 동시 정리 |
| R-2 | "다음 목표"/"미충족" HUD | `hud.gd:154~188` | 문구 라인 삭제, 계기만 남김 |
| R-3 | 목표 방향 화살표(UI 목적지 마커) | `hud.gd:24,26,271~333`, `space_scene.gd:832,850` | 필드·함수 삭제 |
| R-4 | 관문 진행 HUD·이탈 문구 | `hud.gd:174,182~188`, `space_scene.gd:924` | 삭제 |
| R-5 | 엑시움 회수 선행 조건 | `space_scene.gd:1267` `_collect_resource_body()` | 조건 제거, 회수 항상 가능 |
| R-6 | 해독기 선행·필수 재료 보존 | `game_state.gd:858,886,899`, `tuning.gd` `DECODER_RECIPE_INDEX` | 삭제 |
| R-7 | 아르고 조사 지시 대사 | `space_scene.gd:1228` `_investigate_argo()` | 지식 조각 지급으로 대체 |
| R-8 | 강제 온보딩 문구 | `space_scene.gd:1634` 이륙 안내, `planet_scene.gd:320` 산소 안내, `space_scene.gd:230` `_show_intro_if_needed()`, `crafting_panel.gd:147` `_objective_text()` | 삭제 (4.5 최소 안내로 대체) |
| R-9 | 기존 대사 프롤로그 | `scripts/prologue.gd` `LINES`, `scenes/prologue.tscn` | **프롤로그: 요청자 작성 예정**. 스크립트 골격(타자기·건너뛰기·폰트)만 유지하고 `LINES`는 비운다 |
| R-10 | 관문 3회 통과 엔딩 조건 | `space_scene.gd` `_process()`, `game_state.gd:163` | 거리 조건만 남김 |
| R-11 | 레거시 은하·경계 크로스 경로 | `galaxy_map.gd`, `galaxy_generator.gd`, `universe_generator.gd`, `story_state.gd` `Stage`/`BOUNDARY_*`, `space_scene._show_intro_if_needed`·`_request_boundary_crossing`·`_try_story_docking` | 2차 정리(테스트 의존). 1차에서는 `procedural_mode`에서 호출되지 않도록만 유지 |

### 3.2 유지

`procedural_universe.gd`(청크·시드), `resource_node.gd`·`mining_controller.gd`·`mining_effect.gd`, `planet_scene.gd`·`astronaut.gd`·`planet_data.gd`·`planet_sky.gd`, `ship.gd`, `camera_rig.gd`, `virtual_joystick.gd`, `celestial_body.gd`, `resource_hud.gd`, `ui_style.gd`, `impact_effect.gd`, `starfield.gd`(밀도 함수 연동), `nav_gate_lane.gd`(선택 요소로 재해석), `ending_screen.gd`(문구만 수정), `telemetry.gd`(정책 유지), 행성 3종·자원 4종, 착륙 판정 4단계(`SAFE_MAX 150` 등), 제작 카드 UI 골격.

### 3.3 추가

| # | 시스템 | 신규 파일 | 목적 |
| --- | --- | --- | --- |
| A-1 | 지식(발견형 레시피) | `scripts/knowledge.gd` | 레시피 조각·해금 상태 |
| A-2 | 환경 단서 장(field) | `scripts/cosmic_field.gd` | 별 밀도 함수, 중력 이상 벡터, 존 판정 — 순수 계산 |
| A-3 | 자동 저장/이어하기 | `scripts/save_system.gd` | 원자적 저장, 버전 마이그레이션, 복원 |
| A-4 | 타이틀(이어하기 진입) | `scenes/title.tscn`, `scripts/title.gd` | 시작/이어하기/종료 (한글) |
| A-5 | 표면 조사 상호작용 | `mining_controller.gd` 확장 | 랜드마크 조사 → 지식 조각 |
| A-6 | 계기 이상 표현 | `hud.gd` 신규 라인 | 신호 세기·항법 잡음(수치만) |
| A-7 | 별 밀도 시각화 | `starfield.gd` 확장 | 거리 기반 레이어 밀도·색온도 |
| A-8 | 미지 물질 표기 | `resource_hud.gd`, `resource_catalog.gd` | 미발견 엑시움은 "미지 물질" |

---

## 4. 환경 단서 설계

원칙: **모든 단서는 월드 안의 현상이고, 화면 좌표를 가리키는 UI 요소가 아니다.** 금지 대상은 목적지 마커·퀘스트 트래커·나침반이며, 생존 계기(연료·산소·선체·속도)와 무전 기록 열람은 허용한다.

### 4.1 별 밀도 함수

`cosmic_field.gd`에 순수 함수로 둔다. 청크 확률과 배경 별 레이어가 같은 함수를 공유해야 "배경과 실제 천체 밀도가 따로 논다"는 위화감이 없다.

```gdscript
static func star_density(distance: float) -> float:
    # 1.00 (0~12k 고정) → 0.60 (60k) → 0.30 (150k) → 0.08 (300k) → 0.05 (312k+)
    # 구간 사이는 smoothstep 보간이라 존 경계에서 값이 튀지 않는다.
```

- 구현: 구간별 `lerpf` + `smoothstep` 이음. `distance <= 12_000`이면 1.0.
- `d`는 `ship.position.length()`이며, 청크 단위 판정에서는 `chunk_center(coord).length()`를 쓴다. 따라서 **좌표 → 밀도 → 청크 내용**이 모두 결정론적이다(같은 시드·같은 좌표 = 항상 같은 천체). 이 성질이 저장/이어하기 재현성의 기초다.

### 4.2 청크 생성 규칙 변조

현행 `_generate_chunk()` (`procedural_universe.gd:162`)의 `roll` 임계값을 밀도로 변조한다.

```
d     = chunk_center(coord).length()
den   = star_density(d)
roll  = rng.randf()                       # 시드 결정론 유지
p_sys = 0.20 * den
p_clu = 0.12 * den
p_neb = 0.14 * (0.5 + 0.5 * den)
p_met = 0.18 * (1.5 - 0.5 * den)          # 심연에서 소행성대 증가
p_rog = 0.14 * (1.5 - 0.5 * den)
p_der = 0.12 * (1.2 - 0.2 * den)
나머지 = 빈 구역 (심연에서 최대)
```

- 표 전체가 `den`에 따라 연속적으로 변하므로 존 경계에서 갑자기 튀지 않는다.
- `_create_starting_region()` (`procedural_universe.gd:115`)은 손대지 않는다. 케르반·메티아·로카·지구·태양·아르고·성운·`tutorial_exium`·소행성 12개 배치는 유지한다. 단 `tutorial_exium`은 §5에 따라 **선행 조건 없이 회수 가능한 첫 지식 조각원**으로 역할이 바뀐다(위치는 유지).
- 엑시움 등장률은 거리와 반대로 간다: `p_exium_extra = clamp(0.24 * (0.6 + 0.8 * (1 - den)), 0.10, 0.45)`.
- 빈 구역의 "멀리 보이는 항성"도 `0.45 * den`으로 줄인다. 별이 적은 곳에서 별이 많아 보이는 모순을 막는다.
- 실측(R2): 같은 시드·같은 링에서 16개 청크를 뽑으면 24,000 지점 별 12개, 250,000 지점 별 0개.

### 4.3 경계 지역 중력·물리 이상

두 가지를 겹친다. 둘 다 `delta`와 위치만으로 계산되는 결정론 함수다.

**(1) 조석 매듭(tidal knot) 중력장**

- 16,000 px 격자마다 매듭 하나. 매듭 i의 진폭·방향은 `hash(seed, 격자좌표)`로 고정.
- 영향 반경 `R_k = 9,000 px`, 감쇠 `(1 - r/R_k)^2`.
- 합산 가속:

```
A_max(d) = smoothstep(60_000, 300_000, d) * 55.0        # px/s²
g(p)     = limit_length( Σ_knots [ dir_k * (1 - r_k/R_k)^2 ], 1.0 ) * A_max(d)
```

- 합성장을 길이 1로 자르고 진폭을 곱하므로 어떤 지점에서도 55 px/s²를 넘지 않는다.
- 실측(R2): 60,000~310,000 구간을 15° 간격으로 전수 스캔했을 때 최대 42.4 px/s². 방향은 6가지 이상으로 흩어진다.

- 물리 적용: `space_scene.gd` `_physics_process()`에서 `ship.velocity += g(ship.position) * delta`. 최고 속도 4,500에서 55 px/s²는 1초에 55 px/s(약 1.2%) 편향 — "조향이 필요하지만 통제 불가능하지 않은" 수준.
- 정지 상태에서도 밀려나므로 "이상 지역에 들어왔다"가 몸으로 먼저 느껴진다.

**(2) 조향 관성 이상**

- 경계 전조 이후 `Tuning.MAX_TURN_SPEED`(현재 `PI`)에 계수 `turn_scale(d) = lerpf(1.0, 0.82, smoothstep(60_000, 300_000, d))`를 곱한다.
- 기수가 180°/s → 약 148°/s로 느려진다. 수치는 급격한 조작 불능을 만들지 않으면서 "우주가 다르다"를 전달하는 선.

**배치 규칙**

- 매듭은 특정 좌표(아르고·관문·행성)에 겹치지 않게 격자 중심에서 최대 3,000 px만 흔든다.
- `d < 60,000`에서는 `A_max = 0`이므로 정착권·외곽 성계는 완전히 평범한 물리다. 초반 체감 난이도를 올리지 않는다.
- 매듭과 별 밀도는 독립 시드 파생을 쓴다(같은 시드에서 별이 없는 곳에만 이상이 몰리는 상관을 피한다).

### 4.4 시각·계기 표현 규칙

| 대역 | 월드 표현 | 계기 표현 |
| --- | --- | --- |
| 정착권 | 배경 별 255개(3레이어 150·70·35, `starfield.gd` 현행) | 지구 통신 `연결` |
| 외곽 성계 | 별 레이어 알파 ×0.85, 성운 채도 소폭 하락 | `지연` |
| 경계 전조 | 별 레이어 개수·알파 ×0.55, 별빛 색온도 청색 이동, 성단 대신 빈 구역 | `일방 수신` + "항법 잡음" 수치 |
| 심연 | 별 ×0.22, 배경 보랏빛 편향(`DEFAULT_TINT` → 보라), 드라이브 스트리크가 휘어 보임 | `단절` + 잡음 최대 |
| 끝단 | 별 ×0.05 → 0, 배경 완전 검정, 스트리크 백색화 | 계기 전부 정지(값은 유지) |

- 색 규칙: `ui_style.gd`의 "보라색은 미지 물질·경계 현상 전용"을 그대로 따른다. **경계 현상이 실제로 보라로 보이기 시작하는 것이 단서**이고, UI에 보라색 경고를 새로 추가하지 않는다.
- "항법 잡음"은 목적지가 아니라 **정밀도** 정보다. 예: `항법 잡음 · 0.42`(0~1). 방향을 가리키지 않으므로 금지 항목에 해당하지 않는다.
- 삭제 확인: R-2, R-3, R-4를 적용하면 화면에 남는 방향성 요소는 ① 최근접 도킹 대상 1개(현행 `_draw_docking_prompt`의 대상 안내, 화면 안 대상만) ② 착륙 접촉 반경 점선(`_draw_planet_contact_ring`) ③ 관문 링 자체(월드 오브젝트)뿐이다. ①은 "지금 닿을 수 있는 것"을 알려주는 상호작용 안내이지 목적지 지시가 아니다. **Q3 확정: ①②는 환경 단서로 보고 유지한다.** 목적지 마커·퀘스트 트래커·나침반만 금지한다.

### 4.5 튜토리얼 대체: 기본 조작 최소 안내

강제 순서 없이, 다음 4개만 1회성으로 노출한다. 모두 "지금 조작 가능한 것"만 말하고 목적지를 말하지 않는다.

| 시점 | 문구 | 근거 |
| --- | --- | --- |
| 첫 비행 시작 | `WASD / 조이스틱 · Space 브레이크` | 기존 입력 매핑(`game_state.gd:954`) |
| 첫 착륙 완료 | `A/D 이동 · Space 점프 · E 이륙` | `planet_scene.gd` 입력 |
| 첫 노드 근접 | `[F] 길게 눌러 채굴` (모바일: 채굴 버튼) | 이미 존재하는 `_update_prompt()` (`planet_scene.gd:441`) |
| 첫 제작 지식 획득 | `C 제작 패널` | `crafting_panel` 호출 경로 |

- 착륙 판정 기준(150/260/400)은 계기 게이지에 이미 숫자로 표시되므로 별도 설명을 넣지 않는다.
- 산소 소모 규칙은 첫 착륙 안내(R-8)를 삭제하고, **산소 게이지가 표면에서만 줄어드는 것을 관찰로 익히게** 한다.

---

## 5. 발견형 레시피 구조

### 5.1 지식 상태 모델

`knowledge.gd`가 소유한다. 레시피 정의는 `tuning.gd`에서 분리해 `recipe_book.gd`(또는 `knowledge.gd` 내 상수)로 옮긴다.

```
Recipe:
  id: String                      # "oxygen_purifier", "signal_amplifier", ...
  display_name: String
  base_known: bool                # 시작 장비 매뉴얼(정비 3종)
  fragments_required: int         # 1 ~ 4
  fragments_sources: Array[String]  # "derelict" | "landmark" | "signal" | "ruin"
  cost: Dictionary                # {"iron_ore": 2, ...}
  effect: Dictionary              # 회복량 / 상한 / 스캔 반경 / 드라이브 단계
```

상태: `fragments: Dictionary[recipe_id] -> Array[String]`(획득한 조각 ID 집합), `known(recipe_id) = base_known or fragments.size() >= fragments_required`.

- 조각 ID는 `"%s:%s:%d" % [recipe_id, source_body_id, salt]` 형태로 **결정론적으로 파생**한다. 같은 시드·같은 대상은 항상 같은 조각을 주고, 이미 가진 조각은 중복 계상하지 않는다(같은 잔해 파밍으로 해금되는 우회 차단).
- 미발견 레시피는 **존재 자체를 노출하지 않는다.** 제작 패널 목록에 아예 그리지 않는다(현행처럼 잠긴 카드 + 사유 표시하지 않음). 이는 R-2/R-8과 같은 원칙이다.

### 5.2 조각 획득 경로

| 경로 | 행동 | 조각 수 | 비고 |
| --- | --- | --- | --- |
| 폐우주선(`derelict`) 도킹 | 기존 잔해 보상 경로 확장 | 1 | 자원 +2·선체 +10 보상은 유지하고 조각을 추가(`space_scene._try_docking`) |
| 엑시움 신호 회수 | `_collect_resource_body()` | 1 | `tutorial_exium`도 포함. 별도 도구 요구 없음 |
| 행성 랜드마크 조사 | 표면에서 랜드마크 근접 + `F`(채굴 대상이 없을 때) | 1 | `planet_scene._try_investigate_landmark`. 각도 차 × 표면 반지름 < 170px |
| 성단·성운 관측 | 중심에 `radius + 40px` 이내 접근(비행 통과) | 1 | `space_scene._check_observation`. 충돌·도킹 없이 지나가도 된다 |

- 경로별 레시피 풀은 `Knowledge.SOURCE_POOLS`에 고정되어 있다. 폐우주선은 `signal_amplifier`·`drive_mk1`, 성단은 `long_scanner`·`drive_mk1`, 신호는 `signal_amplifier`·`drive_mk2`, 랜드마크는 `long_scanner`·`drive_mk2`·`drive_mk3`.

### 5.3 레시피 목록 (1차 범위)

| id | 표시 이름 | 시작 지식 | 조각 | 재료 | 효과 |
| --- | --- | --- | --- | --- | --- |
| `oxygen` | 산소 정제 | ✔ | 0 | 얼음 1 | 산소 +40 |
| `fuel` | 연료 합성 | ✔ | 0 | 메탄 1 | 연료 +15 |
| `hull` | 선체 보수 | ✔ | 0 | 철광석 1 | 선체 +12 |
| `signal_amplifier` | 신호 증폭기 | ✘ | 2 | 철광석 2 | 엑시움 신호 도킹 판정 반경 ×2.2 |
| `long_scanner` | 장거리 스캐너 | ✘ | 2 | 철광석 3 | 활성 청크 반경 1 → 2(3×3 → 5×5), 방향 화살표 없음 |
| `drive_mk1` | 경계 드라이브 | ✘ | 3 | 엑시움 2 | 드라이브 사용 가능 |
| `drive_mk2` | 드라이브 개량 I | ✘ | 2 | 엑시움 3 | 상한 +800, 연료 소모 −20% |
| `drive_mk3` | 드라이브 개량 II | ✘ | 3 | 엑시움 4 | 상한 +1,200, 경계 조향 이상 50% 상쇄 |

- **조각 수를 낮춘 이유**: 조각 배정이 결정론적(대상별 해시)이라 잔해 하나는 늘 같은 레시피의 조각을 준다. 필요한 조각이 많을수록 같은 경로를 반복해야 해서 "발견"이 아니라 "파밍"이 된다. 조각 2~3개 + 경로 4종이면 여정 중 자연스럽게 모인다.
- 재료는 **레시피당 단일 자원**으로 유지한다(현행 카드 UI가 자원 1종 기준). 그래서 `drive_mk3`는 철광석 대신 엑시움 4개를 쓴다.
- `drive_mk1`이 최종 목표의 유일한 필수 제작물이다. 조각 3개를 어디서 모을지는 자유다(잔해 / 성단 / 신호 / 랜드마크).
- `drive_mk2`·`mk3`는 선택이다. 없어도 300,000에 도달할 수 있고, 있는 편이 편하다.
- 기존 `decoder`(신호 해독기)는 삭제했고 역할은 `signal_amplifier`가 흡수한다.
- **지식과 보유는 다르다**: 지식은 카드가 열리는 조건이고, 효과는 재료를 써서 실제로 제작한 뒤에 붙는다.

### 5.4 관문 재해석

`nav_gate_lane.gd`는 삭제하지 않고 **자연 현상 "경계 균열"**로 바꾼다.

- 진입: 드라이브 가동 중 900 px/s 이상이면 자동으로 나타난다(현행과 동일 트리거).
- 통과: 연료 +4 (현행 유지). 놓침: 연료 -3, **선체 손상 없음**, 감속 ×0.7 (현행 -7/-6/×0.45에서 완화).
- HUD 표시: 삭제(R-4). 관문은 월드에서만 보인다.
- 엔딩 조건에서 제외(R-10). `NAV_GATE_MIN_CLEARED` 상수 삭제. `begin_edge_crossing()`은 거리 조건만 본다.
- 근거: 관문은 "지시받은 목표 3회 달성"이라는 강제 구조의 핵심이었지만, 조향 숙련을 요구하는 재미 자체는 유효하다. 목표에서 보상으로 옮기면 개방형 원칙과 충돌하지 않는다.

### 5.5 제작 UI 변화

- `crafting_panel.refresh()`: `known`이 거짓인 레시피는 행을 생성하지 않는다(현행은 5행 전부 생성 후 사유 표시).
- 상단 `_objective_text()` 삭제(R-8). 대신 `지식 · 4/8` 같은 **현재 보유 지식 수**만 표시한다.
- `crafting_card`의 `reason`(재료 부족/가득 참)은 유지한다. 이건 목적 지시가 아니라 즉시 실행 가능 여부다.

---

## 6. 자동 저장 데이터 구조

### 6.1 저장 시점과 쓰기 방식

| 트리거 | 구현 위치 | 이유 |
| --- | --- | --- |
| 착륙 완료 | `space_scene._finish_transition`, `planet_scene._finish_landing` | 위치·장면이 확정되는 지점 |
| 이륙 완료 | `planet_scene._finish_takeoff`, `space_scene._finish_return_transition` | 동일 |
| 제작 완료 | 두 씬의 `_craft_recipe` 성공 분기 | 진척 손실 방지 |
| 채굴 | `planet_scene._on_resource_collected`(노드 1개마다, 디바운스로 합쳐짐) | 채굴은 빈도가 높아 묶음 |
| 도킹·회수 | `space_scene._try_docking` 보상 지급 | 지식·자원 획득 |
| 랜드마크 조사 | `planet_scene._try_investigate_landmark` | 지식 획득 |
| 프롤로그 완료 | `GameState.complete_prologue` | 시작 위치 확정 |
| 우주 비행 중 30초 간격 | `GameState._tick_autosave` | 장시간 항해 보호 |
| 엔딩 진입 | `space_scene._begin_ending`(즉시 쓰기) | 클리어 기록 |
| 슬롯 확정 | `GameState.start_new_game`(즉시 쓰기) | 현재 슬롯에만 기록 |

- 디바운스 2초(마지막 트리거 기준). 같은 프레임 다중 호출은 1회로 합친다.
- 창 종료(`NOTIFICATION_WM_CLOSE_REQUEST`) 저장은 아직 없다. 종료 직전 상태는 위 트리거와 30초 간격 저장이 덮는다.
- **슬롯 3개(확정)**: `user://edgeward_slot1.json` ~ `user://edgeward_slot3.json`. 슬롯마다 `.tmp`·`.bak`을 따로 둔다. 자동 저장은 **현재 슬롯에만** 쓰고, 다른 슬롯은 건드리지 않는다.
- **원자적 쓰기**: `edgeward_slotN.tmp` 작성 → 성공 시 기존 파일을 `edgeward_slotN.bak`으로 이동 → `tmp`를 `edgeward_slotN.json`으로 rename. 전원 차단·강제 종료에서도 반쪽 파일이 남지 않는다.
- 저장 중에는 게임을 멈추지 않는다(파일 1회 쓰기, 수 KB).

### 6.2 스키마 (v1)

```json
{
  "version": 1,
  "saved_at_unix": 1767225600,
  "play_seconds": 1234.5,
  "world": {
    "seed": 1834729103,
    "mode": "procedural"
  },
  "scene": {
    "kind": "space",
    "planet_id": "",
    "ship_position": [1234.5, -9876.5],
    "ship_heading": 1.5707,
    "ship_velocity": [0.0, 460.0],
    "surface_angle": 0.0,
    "surface_height": 0.0
  },
  "stats": { "fuel": 82.0, "hull": 96.0, "oxygen": 100.0 },
  "inventory": { "ice": 2, "methane": 0, "iron_ore": 3, "exium": 1 },
  "knowledge": {
    "recipes": {
      "signal_amplifier": ["signal_amplifier:starting_derelict:0"],
      "drive_mk1": ["drive_mk1:kerban:1", "drive_mk1:tutorial_exium:0"]
    },
    "landmarks_investigated": ["kerban:2", "metia:0"]
  },
  "progress": {
    "drive_level": 1,
    "drive_active": false
  },
  "bodies": {
    "claimed": { "starting_derelict": true, "0_-1_derelict_1": true },
    "nodes": { "kerban:0": 2, "kerban:1": 3, "roca:4": 0 }
  },
  "flags": { "prologue_seen": true, "ending_seen": false }
}
```

설계 근거(코드와의 대응):

- `world.seed`: `procedural_universe.initialize(seed)`에 그대로 넣는다. `UNIVERSE_SEED`가 0일 때 무작위화되므로(`procedural_universe.gd:33`) **`used_seed`를 저장**해야 한다.
- `scene.ship_position`: 청크는 좌표로 재생성되므로 위치만 있으면 주변 우주가 복원된다. `procedural.update_exploration()`이 3×3을 다시 채운다.
- `bodies.claimed` / `bodies.nodes`: `resource_node_states`가 `planet_id:index` 키를 이미 쓴다(`game_state.gd:703`). 청크 이탈 시 `_retired_states`(`procedural_universe.gd:430`)로만 살아 있는 `derelict` 보상 상태를 파일로 승격한다. 이게 없으면 재시작 후 잔해 보상이 부활한다.
- `knowledge.landmarks_investigated`: 랜드마크 조사 중복 방지.
- 저장하지 않는 것: `story.stage`, 관문 진행, 이탈 횟수, 런 요약 통계. 모두 삭제되었거나 세션 로컬 값이다.
- 슬롯: 3개(확정). 각 슬롯은 자동 저장 + `.bak`을 가지며, 타이틀에서 슬롯별 요약(저장 시각·지구 거리·플레이 시간)을 보여주고 이어할 슬롯을 고른다. 새 게임은 빈 슬롯을 고르거나 기존 슬롯을 덮어쓴다.

### 6.3 복원 순서 (순서를 지켜야 상태가 깨지지 않는다)

1. 파일 읽기 → `version` 확인 → 필요 시 마이그레이션.
2. `world.seed`로 `procedural.initialize(seed)`, `GameState.generate_procedural_universe(seed)` 대체 경로 사용(현행 `generate_procedural_universe`는 시드 인자를 받으므로 그대로 활용).
3. `progress`, `stats`, `inventory` 주입.
4. `knowledge` 주입.
5. `bodies.nodes` → `resource_node_states` 복원, `bodies.claimed` → `body.reward_claimed` 복원(활성 청크 + `_retired_states`).
6. `scene.kind`에 따라 장면 결정:
   - `space`: `returning_to_space=false`, `earth_launch_pending=false`, `ship_start = ship_position`(위치가 0에 가까운 저장은 시작 지점을 유지), 기수·속도는 `restore_pending` 플래그로 `space_scene._ready()`가 소비한다.
   - `planet`: `current_planet = get_landable_index(planet_id)`(실패 시 0), `returning_to_space=true`, `return_angle = surface_angle`, `restore_surface_angle = surface_angle`, `player_in_ship=false`. `planet_scene._ready()`가 이 값을 소비해 착륙 연출·먼지 없이 `_finish_landing()`으로 바로 EXPLORE에 들어간다.
7. `flags.prologue_seen`이 거짓이면 프롤로그부터. 참이면 바로 `space_scene`.

`GameState._ready()`는 우주 생성과 `reset_progress()`까지만 한다. 복원은 타이틀의 `continue_from_slot()`이 호출하고, 그 안에서 `restore_from()`이 순서를 지켜 상태를 되돌린다. `reset_progress()`를 복원 뒤에 부르면 저장 내용을 지우므로 호출 순서가 핵심이다.

### 6.4 실패 처리와 마이그레이션

- 파싱 실패 → `.bak` 시도 → 실패 시 새 게임. 사용자에게 "저장 파일을 읽지 못해 새로 시작합니다" 1회 안내.
- `version`이 미래 값 → 읽기 거부, `.bak` 시도.
- `version` < 현재 → 필드 기본값으로 채우고 저장(마이그레이션 함수 1개).
- 저장 실패(디스크·권한) → 조용히 넘어가고 다음 트리거에서 재시도. 게임 진행을 막지 않는다.

### 6.5 이어하기 진입

- `project.godot`의 `run/main_scene`을 `res://scenes/title.tscn`으로 변경.
- 타이틀: 슬롯 3개 목록(각 슬롯 `이어하기` 또는 `새 게임`) + `종료`. 빈 슬롯은 `새 게임`, 저장된 슬롯은 요약과 함께 `이어하기`/`덮어쓰기`를 제공한다. 한글 전용, `ui_style.gd` 규칙 준수.
- 프롤로그는 **신규 시작에서만** 재생하고, `flags.prologue_seen`으로 재생 여부를 관리한다. (프롤로그: 요청자 작성 예정)
- 타이틀의 씬 전환은 `GameState.auto_change_scenes`를 따른다. 헤드리스 테스트는 이 값을 끄고 슬롯 상태만 검증한다.

---

## 7. 생존 완화 수치

| 항목 | 현행 | 제안 | 근거 |
| --- | --- | --- | --- |
| `OXYGEN_DRAIN_RATE` | 0.6/s (최대 100 → 166초) | 0.35/s (약 285초) | 한 바퀴 83.8초(`PLANET_SURFACE_RADIUS 2000`, `WALK_SPEED 150`)이므로 3바퀴 이상 여유 |
| 산소 고갈 구조 | 선체 -10×(1+n) 누적, 연료 -8, 자원 50% 손실 | 선체 -5 고정, 연료 -5, 자원 25% 손실 | 실수 1회가 회차를 망치지 않게 |
| 구조 시 엑시움·해독기 재료 보존 | 엑시움만 보존(`game_state.gd:836`) | 엑시움 + 현재 목표 제작 재료 보존 | 발견형에서는 "필수 재료"가 유동적이므로 규칙을 단순화 |
| 연료 0 | 잔여 추력 12% | 유지 | 진행 완전 차단 방지 |
| 선체 0 | 게임 오버 | 유지 + 자동 저장으로 재시작 부담 감소 | 패널티 자체는 남긴다 |
| 고속 표면 충돌 | 선체 -30, ×0.35 | 유지 | 고속 판정의 학습 가치 |
| 관문 이탈 | 연료 -7, 선체 -6, ×0.45 | 연료 -3, 손상 없음, ×0.7 | §5.4 |

---

## 8. 서사 골격 연결

- **오프닝(프롤로그: 요청자 작성 예정, 맨 처음)**: 우주 내부가 아닌 곳에서 오는 신호를 받고, 그것이 우주 내 신호가 아님을 확인한 뒤 Past를 회상하고 우주 끝까지 가겠다는 결심으로 이륙하는 장면. **AI는 이 장면의 대사를 작성하지 않는다.** `prologue.gd`의 `LINES`는 빈 배열 + 주석으로 두고, 연출 골격(타자기, `AUTOWRAP_WORD`, `VC_CHARS_AFTER_SHAPING`, Esc/버튼 건너뛰기)만 유지한다.
- **삽입 위치(확정): 맨 처음.** 타이틀 → **프롤로그** → 지구 이륙 순서이며, 프롤로그 안에서 Past 회상이 이어진다. 스토리 내용은 **미정이므로 비워 둔다** — `prologue.gd`의 `LINES`는 빈 배열, 회상 블록도 자리만 잡고 대사는 넣지 않는다. 데이터로는 `flags.prologue_seen`·`flags.past_seen`만 둔다.
- **엔딩**: 거리 도달 → 흰 화면 페이드(`STORY_ENDING_FADE_DURATION 1.5`) → 엔진 정지(추력 0·속도 0·계기 정지, 현행 `_on_ending_whiteout()`이 이미 `ship.thrust_power = 0`, `velocity = ZERO`, HUD 숨김을 수행) → 문구. 문구에서 관문 관련 요약을 제거하고 `확장판에서 계속` 떡밥을 유지한다(`ending_screen.gd:68~76`).
- 지구 통신 4단계(`연결 → 지연 → 일방 수신 → 단절`)는 유지한다. 방향을 알려주지 않는 서사 계기이자, 거리의 감각을 전달하는 환경 단서다.

---

## 9. 코드 수정 파일 목록 (실제 분석 기반)

### 9.1 수정

| 파일 | 함수/위치 | 변경 | 규모 |
| --- | --- | --- | --- |
| `scripts/game_state.gd` | `can_recover_exium`(290), `unmet_requirements`(295), `unmet_requirement_text`(308), `next_objective`(317), `next_objective_kind`(348), `current_blocker_text`(369), `_would_spend_critical_reserve`(886), `resource_index_is_decoder`(899) | 삭제 | 대 |
| `scripts/game_state.gd` | `investigate_argo`(205), `argo_salvage_amount`(224) | 지식 조각 지급으로 재작성(막힘 보충 로직 삭제) | 중 |
| `scripts/game_state.gd` | `crafting_unavailable_reason`(858), `craft_recipe`(903) | 선행 조건 삭제, `knowledge.known()` 검사로 교체, `drive_level` 처리 | 중 |
| `scripts/game_state.gd` | `begin_edge_crossing`(163) | 관문 조건 제거, 거리만 확인 | 소 |
| `scripts/game_state.gd` | `_ready`(85), `reset_progress`(654), `generate_procedural_universe`(106) | 세이브 복원 경로 삽입, 상태 필드 추가(`drive_level`, knowledge 핸들) | 대 |
| `scripts/game_state.gd` | `exium_revealed`(385), `note_exium_encounter`(390) | "미지 물질" 표기 정책으로 단순화 | 소 |
| `scripts/procedural_universe.gd` | `_generate_chunk`(162~183) | 밀도 변조 확률표 적용 | 중 |
| `scripts/procedural_universe.gd` | `update_exploration`(61), `_needed_resource`(367) | `needs`에서 퀘스트 관련 `seek_exium` 제거, 저장 연동용 상태 접근 추가 | 소 |
| `scripts/hud.gd` | `_draw_voyage_status`(154~188) | 다음 목표·미충족·관문 라인 삭제, 계기 라인만 유지 + 항법 잡음 추가 | 중 |
| `scripts/hud.gd` | `_draw_objective_indicators`(271), `_draw_edge_marker`(291), `_clamp_indicator`(316), `objective_marker`(24), `cruise_info`(26) | 삭제 | 중 |
| `scripts/space_scene.gd` | `_update_objective_marker`(832), `_compute_objective_marker`(850), `_nearest_unclaimed_exium`(896), `_nearest_planet_for_ring`(910) | 화살표 관련 삭제, 착륙 링은 유지 | 중 |
| `scripts/space_scene.gd` | `_process`(754) 엔딩 분기 | 관문 조건 삭제, 거리 + 드라이브만 | 소 |
| `scripts/space_scene.gd` | `_update_high_speed`(924) | 관문 페널티 완화, UI 문구 삭제 | 중 |
| `scripts/space_scene.gd` | `_collect_resource_body`(1267) | 해독기 게이팅 제거, 지식 조각 지급 | 중 |
| `scripts/space_scene.gd` | `_investigate_argo`(1228) | 지시 대사 삭제, 조각 지급 연출 | 중 |
| `scripts/space_scene.gd` | `_physics_process`(786) | 중력 이상 가속 적용, 조향 계수 | 중 |
| `scripts/space_scene.gd` | `_update_earth_launch`(1634) | 온보딩 문구 삭제 | 소 |
| `scripts/space_scene.gd` | `_show_intro_if_needed`(230), `_request_boundary_crossing`(291), `_begin_boundary_crossing`(312), `_try_story_docking`(1305) | 레거시 경로 분리(2차 삭제) | 중 |
| `scripts/space_scene.gd` | `_try_docking`(1188) | 잔해 보상에 지식 조각 추가 | 소 |
| `scripts/planet_scene.gd` | `_finish_landing`(305), `_finish_takeoff`(630) | 저장 훅 | 소 |
| `scripts/planet_scene.gd` | `_update_prompt`(441), `_update_landing`(295) 부근 산소 안내(320) | 안내 삭제, 랜드마크 조사 프롬프트 추가 | 중 |
| `scripts/crafting_panel.gd` | `_objective_text`(147), `refresh`(104) | 목표/미충족 문구 삭제, 미발견 레시피 숨김, 지식 카운터 | 중 |
| `scripts/crafting_card.gd` | `update_data` 사유 표시부 | 잠금 사유 → 재료/가득참만 | 소 |
| `scripts/tuning.gd` | `REQUIRED_LANDINGS`·`REQUIRED_MINING`·`EXIUM_PER_DRIVE`·`DECODER_RECIPE_INDEX`·`NAV_GATE_MIN_CLEARED` | 삭제 | 소 |
| `scripts/tuning.gd` | `CRAFTING_RECIPES`(6~21), `OXYGEN_*`, `OXYGEN_RESCUE_*`, `NAV_GATE_MISS_*` | 발견형 레시피 정의로 이관, 완화 수치 적용 | 중 |
| `scripts/tuning.gd` | 신규 상수 | `STAR_DENSITY_*`, `GRAVITY_ANOMALY_*`, `TURN_ANOMALY_SCALE`, `SAVE_PATH`, `SAVE_INTERVAL`, `AUTOSAVE_DEBOUNCE` | 소 |
| `scripts/nav_gate_lane.gd` | `gate_is_reachable`(174), `all_reachable`(185), `update`(136) | 페널티 완화 반영, 강제 판정 제거 | 소 |
| `scripts/story_state.gd` | `Stage`, `BOUNDARY_ID`, `can_cross_boundary` 등 | 1차 유지(2차 삭제), `earth_link`만 사용 | 소 |
| `scripts/ending_screen.gd` | `_draw`(61~76) | 관문 요약 제거, 문구 정리 | 소 |
| `scripts/starfield.gd` | `LAYER_SPECS`(6), `_ready`(20) | 거리 기반 밀도·색온도 변조 | 중 |
| `scripts/resource_hud.gd` | 표시 규칙 | 미발견 엑시움 "미지 물질" 표기 | 소 |
| `project.godot` | `run/main_scene` | `res://scenes/title.tscn` | 소 |
| `scenes/prologue.tscn`, `scripts/prologue.gd` | `LINES` | **프롤로그: 요청자 작성 예정** | 소 |
| `README.md` | 전체 | 새 루프·조작·저장·테스트 반영 | 중 |

### 9.2 신규

| 파일 | 역할 |
| --- | --- |
| `scripts/cosmic_field.gd` | `star_density(d)`, `gravity_at(pos, d)`, `turn_scale(d)`, `zone_of(d)`, `nav_noise(d)` — 전부 순수 함수, 헤드리스 테스트 가능 |
| `scripts/knowledge.gd` | 레시피 정의·조각 집합·해금 판정·직렬화 |
| `scripts/save_system.gd` | 원자적 쓰기, 읽기, 마이그레이션, 디바운스 |
| `scenes/title.tscn`, `scripts/title.gd` | 시작/이어하기/종료 |
| `tests/cosmic_field_runner.gd` | 밀도 단조성·존 경계 연속성·중력장 결정론·정착권 무영향 |
| `tests/knowledge_runner.gd` | 조각 중복 무시·해금 순서 무관·미발견 비노출 |
| `tests/save_load_runner.gd` | 왕복 동일성(위치·자원·노드·지식·클레임), 손상 파일 폴백, 버전 마이그레이션 |
| `tests/open_world_runner.gd` | 체인 부재 검증(해독기 없이 엑시움 회수, 관문 0회로 엔딩, 임의 순서 진행) |

### 9.3 테스트 영향 (기존 스위트가 검증하는 전제가 바뀐다)

| 테스트 | 현행 검증 | 조치 |
| --- | --- | --- |
| `tests/m8_core_loop_runner.gd` | 아르고·해독기 없이는 엑시움 회수 불가, `tutorial_exium` 우회 차단, 관문 3회 필요 | **R1에서 삭제 완료**. `open_world_runner`가 대체 |
| `tests/m8_2_ui_quest_runner.gd` | 다음 목표 문구가 진행을 추종, 목표 화살표 일치 | **R1에서 삭제 완료**. 목표 시스템 자체가 사라짐 |
| `tests/systems_runner.gd` | 해독기 선행 조건·필수 재료 보존 | R1에서 변경 없이 통과(해당 검증은 게임 로직 쪽에서 제거됨) |
| `tests/story_runner.gd` | 레거시 은하·경계 크로스 | 2차 정리 시 삭제 |
| `tests/procedural_voyage_runner.gd` | 프롤로그·이륙·엑시움 도킹·드라이브·엔딩 | **R1 반영 완료**: 해독기·관문 조건 제거, 선행 없는 신호 회수·관문 0회 엔딩 검증 |
| `mining_runner`, `transition_runner`, `universe_runner`, `galaxy_*_runner`, `warp_runner`, `story_runner` | 물리·채굴·카메라·전환·레거시 | R1에서 변경 없이 통과 |
| `tests/m8_1_camera_drive_runner.gd` | 드라이브 토글·카메라·갇힘·관문 측정 | **R1 반영 완료**: 드라이브 준비를 엑시움만으로 단축, 관문 최소 통과 검증을 측정 문구로 전환 |
| `tests/crafting_panel_runner.gd` | 카드 5장·해독기 잠금 사유 | **R1 반영 완료**: 카드 4장, 선행 없는 드라이브 제작 검증 |

---

## 10. 마일스톤

| 단계 | 내용 | 완료 정의 |
| --- | --- | --- |
| **R1 개방화 (완료)** | 체인·HUD 목표·화살표·온보딩 문구 제거, 해독기 게이팅 제거, 관문은 보상으로 | `open_world_runner` 통과 + 기존 15개 스위트 회귀 없음 |
| **R2 환경 단서 (완료)** | `cosmic_field.gd`, 청크 확률 변조, 중력·조향 이상, 별 밀도 시각화, 계기 잡음 | `cosmic_field_runner` 통과 + 기존 16개 스위트 회귀 없음. 60,000 이하 무영향 확인 |
| **R3 발견형 제작 (완료)** | `knowledge.gd`, 조각 획득 4경로, 레시피 8종, 제작 UI 개편, 개량 3종 효과 | `knowledge_runner` 통과 + 기존 17개 스위트 회귀 없음. 미발견 레시피 비노출 |
| **R4 저장 (완료)** | `save_system.gd`, 타이틀, 이어하기, 복원 순서 | `save_load_runner` 통과 + 기존 19개 스위트 회귀 없음 |
| **R5 서사 (완료)** | 프롤로그 골격(빈 `LINES`·`PAST_LINES`), 엔딩 문구·엔진 정지, Past 삽입 지점, `flags.past_seen` | `prologue_runner` 통과 + 기존 20개 스위트 회귀 없음. 작성자 문구 삽입 시 재생 확인 |
| **R6 정리 (완료)** | 레거시 은하·경계 경로 삭제, `story_state` 축소, README·테스트 정리 | 15개 스위트 통과, 사용하지 않는 파일 0, 미참조 Tuning 상수 0 |
| **R7 메뉴 (완료)** | 타이틀 메인/플레이/슬롯/설정, 설정 파일, 일시정지(두 씬 공용) | `menu_runner` 통과 + 15개 스위트 회귀 없음. 설정은 재실행 후에도 유지 |

각 단계는 이전 단계의 테스트를 깨지 않는다. `godot --headless` 스위트는 README에 명시된 목록을 갱신해 유지한다.

---

## 11. 리스크

| 리스크 | 영향 | 완화 |
| --- | --- | --- |
| 저장 복원 순서 오류(`reset_progress`가 복원을 덮어씀) | 진행 소실 | `save_load_runner`의 왕복 테스트를 R4의 첫 작업으로 |
| 청크 밀도 변조로 시작 지역 인근 체감이 달라짐 | 초반 인상 훼손 | `d < 12,000`에서 `den = 1.0` 고정, 기존 확률표와 동일하게 유지 |
| 중력 이상이 조작 불능으로 느껴짐 | 이탈 | 55 px/s² 상한, 정착권 0, 계기로 잡음 수치 제공 |
| 랜드마크 조사 입력이 채굴 `F`와 충돌 | 조작 혼란 | 대상 판정 우선순위: 노드 근접 → 랜드마크 근접. 프롬프트로 현재 대상 표시 |
| 목적 지시 제거 후 길을 잃음 | 이탈 | 환경 단서의 단조성(거리 ↑ → 별 ↓)과 계기 잡음으로 방향 감각 보장. 필요 시 12장 Q1 |
| 씬 전환 유지 해석 불승인 | 일정 급증 | 0.1의 대안을 2차 과제로 분리 |

---

## 12. 확정된 결정 (2026-12-29 요청자 승인)

| # | 질문 | 확정 | 설계 반영 |
| --- | --- | --- | --- |
| Q1 | 첫 30분의 방향 감각 보조 장치 | **Q3에 포함해 해결** | §4.4 |
| Q2 | 저장 슬롯 수 | **3개** | §6.1·§6.2·§6.5: `edgeward_slot1~3.json`, 슬롯별 `.bak`, 타이틀에 슬롯 3개 목록 |
| Q3 | 최근접 도킹 안내·착륙 접촉 점선의 성격 | **환경 단서로 본다(유지)** | §4.4: 둘 다 "지금 닿을 수 있는 것"의 표시이지 목적지 지시가 아니므로 유지. 금지 대상은 목적지 마커·퀘스트 트래커·나침반 |
| Q4 | "연속 항해 = 월드 연속성" 해석 | **승인** | §0.1 |
| Q5 | 프롤로그 삽입 지점 | **맨 처음** (타이틀 → 프롤로그 → 이륙) | §8. 스토리 내용은 미정이므로 **비워 둔다** |
| Q6 | Past 삽입 지점 | **맨 처음** (프롤로그 내부, 결정 전이므로 **비워 둔다**) | §8 |

스토리(프롤로그 대사·Past 내용)는 아직 결정되지 않았으므로 문서·코드 어디에도 내용을 채우지 않는다. 삽입 지점과 데이터 플래그만 남긴다.

---

## 13. 구현 진행 기록

### R1 개방화 (완료, 이 PR에 포함)

적용:

- `game_state.gd`: `can_recover_exium` / `unmet_requirements` / `unmet_requirement_text` / `next_objective` / `next_objective_kind` / `current_blocker_text` / `decoder_status_text` / `_would_spend_critical_reserve` / `resource_index_is_decoder` / `investigate_argo` / `argo_salvage_amount` / `remaining_resource_total` 삭제. `decoder_ready` 필드와 해독기 레시피 제거. `begin_edge_crossing()`에서 관문 조건 제거. 런 요약에서 관문 분모 제거.
- `tuning.gd`: `DECODER_RECIPE_INDEX` / `DECODER_SEARCH_ITEM` / `REQUIRED_LANDINGS` / `REQUIRED_MINING` / `EXIUM_PER_DRIVE` / `NAV_GATE_MIN_CLEARED` / `NAV_GATE_MISS_HULL` 삭제. `DRIVE_RECIPE_INDEX` 4 → 3. `NAV_GATE_MISS_FUEL` 7 → 3, `NAV_GATE_MISS_SLOW` 0.45 → 0.7.
- `hud.gd`: `_draw_voyage_status()`에서 다음 목표·미충족·관문·진행 바 제거(지구 거리·드라이브 상태·속도만 남김). `_draw_objective_indicators` / `_draw_edge_marker` / `_clamp_indicator` / `objective_marker` / `cruise_info` 삭제.
- `space_scene.gd`: 목표 마커 계산·갱신 삭제. 엔딩은 드라이브 가동 + 거리만 확인. 관문은 "경계 균열" 보상으로 완화(선체 손상·게임 오버 제거), 링 방향 화살표 삭제. 엑시움 회수 게이팅과 경계 신호 재동조 우회로 삭제. 아르고 전용 조사 제거(일반 잔해 보상으로 통일). 이륙 온보딩 문구 삭제.
- `planet_scene.gd` / `crafting_panel.gd` / `resource_icons.gd`: 첫 착륙 산소 안내 제거, 제작 패널의 다음 목표/미충족 문구 제거, 해독기 아이콘·색 분기 제거.
- 테스트: `m8_core_loop_runner`, `m8_2_ui_quest_runner` 삭제. `open_world_runner` 신규. `procedural_voyage_runner`, `m8_1_camera_drive_runner`, `crafting_panel_runner` 개방형 기준으로 갱신.
- `README.md`: R1 진행 상황 절 추가, 레시피·조작·테스트 목록 갱신, M8~M8.2 절을 이력으로 표기.

검증: Godot 4.8 headless에서 16개 스위트 전부 통과(회귀 0).

다음 단계는 R2(환경 단서: `cosmic_field.gd`, 청크 밀도 변조, 중력·조향 이상, 별 밀도 시각화)다.

### R2 환경 단서 (완료, 이 PR에 포함)

적용:

- `scripts/cosmic_field.gd`(신규): `star_density` / `zone_of` / `nav_noise` / `turn_scale` / `chunk_weights` / `exium_chance` / `gravity_at`. 모두 상태 없는 순수 함수이며 좌표·월드 시드로만 결정된다.
- `scripts/tuning.gd`: `STAR_DENSITY_*`, `GRAVITY_ANOMALY_*`, `TURN_ANOMALY_FLOOR`, `NAV_NOISE_HOME` 추가.
- `scripts/procedural_universe.gd`: `_generate_chunk()`가 별 밀도 가중치(`chunk_weights`)로 종류를 고르고, 엑시움 확률을 `exium_chance`로 뽑는다. 빈 구역의 원거리 항성도 밀도를 따른다.
- `scripts/ship.gd`: `turn_rate_scale` 추가, 회전 상한에 적용. `reset()`에서 1.0 복귀.
- `scripts/space_scene.gd`: `_physics_process()`에서 위치 기반 중력 이상 가속과 거리 기반 조향 계수를 적용. `_update_environment()`가 별 밀도를 배경에 전달.
- `scripts/starfield.gd`: 별마다 `keep` 임계값을 두고 밀도 이하만 그린다. 밀도가 낮을수록 별빛이 청색 → 보랏빛으로 이동하고 알파도 줄어든다.
- `scripts/hud.gd`: `항법 잡음 · 0.42` 계기 한 줄 추가(방향을 가리키지 않는 정밀도 값).
- `tests/cosmic_field_runner.gd`(신규): 밀도 단조성·범위·연속성, 존 판정, 정착권 무영향, 중력장 결정론·상한·방향 분산, 조향·잡음 단조성, 가중치 합, 청크 재현성, 먼 구역 별 감소, 배경 별 레이어 감소.

실측: 별 밀도 24,000에서 0.9375 / 250,000에서 0.137. 같은 시드 16청크 기준 별 개수 24,000 지점 12개 → 250,000 지점 0개. 중력 이상 최대 42.4 px/s²(상한 55). 배경 별 255개 → 밀도 0.5에서 120개 → 0.05에서 11개.

### R3 발견형 제작 (완료, 이 PR에 포함)

적용:

- `scripts/knowledge.gd`(신규): 레시피 8종 정의(정비 3 + 발견 5), 조각 집합, `known()`/`collect()`/`add_fragment_for()`, 경로별 레시피 풀, `to_dict()`/`from_dict()`.
- `scripts/tuning.gd`: `CRAFTING_RECIPES`·`DRIVE_RECIPE_INDEX` 제거(정의는 Knowledge로 이관). 개량·증폭기·스캐너 수치 추가.
- `scripts/game_state.gd`: `knowledge` 인스턴스, `acquire_fragment()`, `investigate_landmark()`, `knowledge_summary_text()`, 지식과 분리된 보유 상태(`has_signal_amplifier`, `has_long_scanner`, `drive_upgrade_1/2`), 파생 효과(`drive_speed_cap()`, `drive_fuel_burn()`, `turn_anomaly_relief()`), 미발견 레시피는 `"지식 부족"`으로 차단.
- `scripts/procedural_universe.gd`: `set_scanner_bonus()`로 활성 청크 반경 1 → 2.
- `scripts/ship.gd`·`scripts/space_scene.gd`: 개량 상한·연료 소모, 조향 이상 상쇄, 신호 증폭기 도킹 반경, 폐우주선·신호·성단 조각 획득, 숫자 키 1~8.
- `scripts/planet_scene.gd`: 랜드마크 조사(`F`, 채굴 대상이 없을 때), 조사 프롬프트, 모바일 채굴 버튼으로도 조사.
- `scripts/crafting_panel.gd`: 미발견 레시피는 행 자체를 그리지 않고, 상단은 `지식 · n/8` 카운터만 표시.
- `tests/knowledge_runner.gd`(신규): 레시피 표, 조각 결정론·중복 차단, 지식 없이 제작 차단, 해금 후 제작, 랜드마크 1회성, 개량·스캐너·증폭기 효과, 패널 노출 규칙, 직렬화 왕복.

실측: 조각 3개로 해금되는 드라이브, 개량 II 최고 속도 4,500 → **6,500**, 스캐너 활성 반경 1 → 2.

### R4 자동 저장·이어하기 (완료, 이 PR에 포함)

적용:

- `scripts/save_system.gd`(신규): `class_name SaveSystem`, `VERSION=1`, `SLOT_COUNT=3`. 슬롯 경로는 `user://edgeward_slot<N>.json` + `.tmp` + `.bak`. 쓰기는 `tmp` 작성 → 기존 본 파일을 `.bak`으로 복사 → 본 파일 삭제 → `rename`. 읽기는 본 파일 → `.bak` → 빈 사전. `_migrate()`가 빠진 절을 기본값으로 채우고 미래 버전은 거부한다. `slot_summary()`·`delete_slot()`·`has_any_slot()`.
- `scripts/game_state.gd`: 저장 상태(`current_slot`, `game_started`, `save_enabled`, `current_scene_kind`, `player_position/heading/velocity`, `surface_angle`, `restore_pending`, `ending_seen`), `start_new_game()`, `continue_from_slot()`, `snapshot()`, `restore_from()`, `save_now()`, `request_autosave()`, `_tick_autosave()`. 이벤트 후 2초 디바운스, 최대 30초 간격.
- `scripts/procedural_universe.gd`: `claimed_state()` / `apply_claimed_state()` — 아직 생성되지 않은 청크(`_retired_states`)까지 보상 수령 상태를 기억한다.
- `scripts/space_scene.gd`: 매 프레임 위치·기수·속도를 `GameState`에 기록, `restore_pending` 소비, 도킹·제작·착륙·이륙에서 자동 저장 요청, 엔딩 진입 시 `ending_seen=true` + 즉시 저장.
- `scripts/planet_scene.gd`: 표면 복원 시 저장된 각도에서 착륙 연출 없이 걷기 상태로 시작, 매 프레임 `surface_angle` 기록, 채굴·조사·제작·착륙·이륙에서 자동 저장 요청.
- `scenes/title.tscn` + `scripts/title.gd`(신규): 슬롯 3개 요약(저장 시각·플레이 시간·거리·지식 n/8·드라이브·우주/표면), `이어하기`·`새 게임`·`덮어쓰기` 확인 창·`종료`, 숫자 1~3 즉시 실행. `run/main_scene`을 `res://scenes/title.tscn`으로 변경.
- `tests/save_load_runner.gd`(신규): 슬롯 경로, 원자적 쓰기와 백업 생성, 깨진 본 파일 → `.bak` 복구, 빈 파일, 마이그레이션, 미래 버전 거부, 스냅샷 → 오염 → 복원 왕복(시드·인벤토리·지식·천체 상태·위치·속도), 표면 복원, 자동 저장 디바운스, 타이틀의 슬롯 표시·이어하기·덮어쓰기 전환.

실측: 20개 스위트 통과. 디바운스 0.5초 시점 파일 없음 → 2.5초 시점 1회 기록. 저장 파일 크기 약 2KB(슬롯당, 실측 1,989바이트).

### R5 서사 골격 (완료, 이 PR에 포함)

적용:

- `scripts/prologue.gd`: `LINES`(오프닝)와 `PAST_LINES`(Past 회상)를 빈 배열로 두고 **프롤로그: 요청자 작성 예정**을 명시했다. `_sequence`가 두 배열을 이어 붙이고 `past_start_index()`가 삽입 지점을 알려준다. 문구가 비면 `_ready`에서 곧바로 `_finish()`로 넘어가 장면을 붙잡지 않는다. 타자기·단어 단위 줄바꿈·Enter/Space/클릭 진행·Esc·건너뛰기 버튼은 그대로 유지했다.
- `scripts/game_state.gd`: `past_seen` 추가(초기화·`complete_prologue`·snapshot·restore). `scripts/save_system.gd`는 `flags.past_seen`이 없는 저장을 `prologue_seen` 값으로 채운다.
- `scripts/ending_screen.gd`: 문구를 `lines()` 데이터로 분리하고 `엔진: 정지` 계기 한 줄을 추가했다. 관문·목표 요약은 없고 `EDGEWARD` · `확장판에서 계속` 떡밥을 유지한다.
- `scripts/space_scene.gd`: 엔딩 진입 시 `drive_active = false` + `_apply_drive_state()`로 엔진을 정지하고, 그 상태를 저장한다.
- `tests/prologue_runner.gd`(신규): 여백 확인, 빈 프롤로그 즉시 종료, 연출 골격(배경·버튼·타자기·진행·Esc), 작성자 문구 주입 시 프롤로그 → Past 순서 재생, `past_seen` 왕복·마이그레이션, 엔딩 엔진 정지와 문구 구성.
- `tests/m8_1_camera_drive_runner.gd`·`tests/procedural_voyage_runner.gd`: 레거시 프롤로그 대사(10행) 전제를 "빈 프롤로그 즉시 완료"로 교체. 크리티컬 패스 추정의 프롤로그 행 수는 0으로 조정했다.

실측: 21개 스위트 전부 통과(회귀 0). 엔딩 문구 6줄(요약·재시작 안내 제외), 프롤로그 빈 상태에서 타이틀 → 이륙까지 장면 정지 없음.

### R6 레거시 정리 (완료, 이 PR에 포함)

적용:

- 삭제한 파일 5종: `scripts/galaxy_generator.gd`, `scripts/universe_generator.gd`, `scripts/galaxy_map.gd`, `scripts/story_panel.gd`, `scripts/warp_effect.gd`.
- 삭제한 테스트 8종: `story_runner`, `warp_runner`, `galaxy_layout_runner`, `galaxy_systems_runner`, `galaxy_stats`, `universe_runner`, `universe_systems_runner`, `screenshot_runner`.
- `scripts/game_state.gd`: `generate_universe`, `_system_generation_config`, `_load_system`, `_save_current_system_state`, `get_system_by_id`, `switch_system`, `galaxy_systems`, `galaxy_seed`, `current_system_id`, `_saved_body_states`, `procedural_mode` 삭제. `begin_edge_crossing()`은 `drive_ready`만 본다. 저장 스키마 `world.mode` 제거(시드만 기록).
- `scripts/space_scene.gd`: 은하 지도·워프(`Phase.WARP`, `_request_warp`, `_update_warp`)·경계 넘기(`_request_boundary_crossing`, `_begin_boundary_crossing`)·이야기 창(`_build_story_panel`, `_open_story_*`, `_on_story_action`)·구역 안내(`_zone_for_position`, `_zone_label`)·`_try_story_docking`·`_show_intro_if_needed`·`_build_warp_effect`·`_system_type_label`·`_earth_link_notice` 삭제.
- `scripts/story_state.gd`: `Stage`·`BOUNDARY_ID`·`MATERIAL_ROLE`·경계 충전·워프 카운트·`select_story_system`·`warp_hops` 삭제. 남은 것은 `EarthLink` 4단계와 `intro_seen`(프롤로그 재생 여부)뿐이다.
- `scripts/tuning.gd`: 미참조 상수 47개 삭제(은하 배치·궤도대·행성 이름 풀·위성·혜성·잔해·성운·소행성 밴드, 경계 워프 수치, 핸드오프 좌표, `TELEMETRY_FLAG`).
- `scripts/procedural_universe.gd`·`planet_data.gd`·`celestial_body.gd`: `story_role == "material_source"`와 `"boundary_signal"` 경로 삭제(아르고 비컨은 유지).
- `scripts/starfield.gd`: 쓰이지 않게 된 `set_system_tint()` 삭제.
- 갱신 테스트: `open_world_runner`·`procedural_voyage_runner`는 삭제된 경로를 `has_method()` 부재로 검증하고, `m8_1_camera_drive_runner`는 이야기 창·`Phase.WARP` 전제를 제거했다.

실측: 15개 스위트 전부 통과. `scripts/` 68개 파일 모두 참조됨, Tuning 상수 미참조 0개. 은하 관련 코드 약 1,900줄(스크립트 5종 + 테스트 8종) 삭제.

### R7 메뉴·설정·일시정지 (완료)

적용:

- `scripts/game_settings.gd`(신규): `user://edgeward_settings.json` 하나에 `assisted_mode`·`touch_mode`(auto/on/off)·`autosave`를 보관. `normalize()`가 기본값과 모르는 값을 정리하고, 파일이 없거나 깨져도 기본값으로 읽는다.
- `scripts/settings_panel.gd`(신규): 타이틀과 일시정지가 함께 쓰는 설정 패널. 값을 누르면 즉시 적용·저장하고, `기본값`·`닫기`를 제공한다.
- `scripts/pause_menu.gd`(신규): `CanvasLayer` + `PROCESS_MODE_ALWAYS`. `계속하기/설정/타이틀로/게임 종료`, 터치용 `일시정지` 버튼(HUD 오른쪽 계기 블록 아래 y 204~250). `타이틀로`는 저장 후 `GameState.return_to_title()`.
- `scripts/title.gd`: 메인(`플레이/설정/종료`) → 플레이(`새로하기` + 저장된 슬롯의 `이어하기`) → 슬롯 선택(3개, 기록이 있으면 덮어쓰기 확인) → 설정 구조로 재구성. 숫자 1~3과 Esc 뒤로가기를 유지.
- `scripts/game_state.gd`: `touch_mode`·`autosave_enabled`, `load_settings()`/`apply_settings()`/`settings_snapshot()`/`save_settings()`/`reset_settings()`, `touch_input_enabled()`, `return_to_title()`. 자동 저장 스위치는 `request_autosave()`·`_tick_autosave()`만 막고 `save_now()`는 그대로 둔다.
- `scripts/space_scene.gd`·`scripts/planet_scene.gd`: 일시정지 메뉴 부착, Esc 우선순위(제작 패널 → 일시정지), 터치 조작 설정 반영(`GameState.touch_input_enabled()`, "auto"가 아니면 입력 장치에 따른 자동 전환을 멈춘다), 터치 시 일시정지 버튼 노출.
- `tests/menu_runner.gd`(신규): 설정 파일 정규화·복구·순환, 설정 적용·저장·복원, 자동 저장 스위치, 타이틀 메뉴 구조와 플레이 분기, 설정 패널 동작, 일시정지 트리 정지·Esc·설정·타이틀 복귀, 두 씬의 Esc 일시정지와 제작 패널 우선 처리.

실측: 16개 스위트 전부 통과(회귀 0). 설정 파일은 3개 키 JSON, 일시정지 중에도 Esc·버튼 동작, `타이틀로` 시 슬롯 파일 갱신 확인.
