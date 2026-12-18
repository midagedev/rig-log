# Three.js 복셀 과제: 공개 벤치마크 목록과 쓰는 법

영상 촬영과 하네스·모델 비교에 쓸 공개 Three.js 복셀 과제를 정리한다. 우리가 문구를 지어낸 과제 대신, 프롬프트가
공개돼 있고 남이 같은 조건으로 다시 돌릴 수 있는 과제를 쓴다. 2026-12-18 조사(사용자 요청: "정형화된 프롬프트,
웹에서 리서치")를 바탕으로 했다. 각 항목에는 직접 읽은 것과 남의 요약으로만 본 것을 따로 표시한다.

## 고르는 법

| 용도 | 과제 | 이유 |
|---|---|---|
| 영상 테이크 (에이전트가 하나를 만드는 장면) | **WorldBench** | 프롬프트가 고정·공개돼 있다. 키 없이 도는 정적 검사기가 있다. 결과물이 HTML 한 장이라 녹화 kit으로 바로 찍는다. |
| 하네스 비교 (같은 모델, 다른 하네스) | **WorldBench**, 3회 이상 인터리브 | 2026-12-11에 tongs·pi·dsh로 이미 rig를 만들었다(아래). |
| 모델 품질 인용 | VoxelBench 리더보드 인용만 | 사람 투표 기반이고 프롬프트 세트가 공개돼 있지 않아 우리가 재현할 수 없다. |
| 한국어 (복셀 테이크와 한 쌍으로) | **toktape `eval` kogen** (+ KMMLU) | 같은 서버, 같은 모델로 돈다. 심판 모델·네트워크·사람 없이 규칙 채점기로 판정한다. 아래 절. |
| 대규모 장면 스트레스 | AA "Voxel Kingdom" (선택) | 복셀 50만 개 이상. 점수 기준이 없으니 영상에서 "통과"를 주장하지 않는다. |

## WorldBench (기본)

- 논문: arXiv 2610.10622, <https://arxiv.org/abs/2610.10622>
- 저장소: <https://github.com/KrishBakshi/worldbench>, 프롬프트는 `prompts/prompt.md`(논문 Appendix A와 같다).
- 과제: 약 2,000단어 프롬프트 하나. 모델은 Three.js 복셀 세계를 담은 self-contained HTML 파일 하나를 낸다. 떠 있는
  섬, 바이옴 10개, 물리, 낮/밤과 계절 순환을 요구한다(GameDev.net 재게시 요약 기준; 문구 자체는 저장소에서 읽는다).
- 검사 도구:
  - `check_input_ready`, `world_lint`: 키 없이 돈다. 페이지 로드, 콘솔 오류, 구조 항목을 본다.
  - Gemini 심판: Gemini API 키가 있어야 한다. 우리는 키가 없어서 돌린 적이 없다.
  - 재게시 요약에 따르면 코드 기반 평가와 시각 평가가 일부 항목에서 엇갈린다. 심판 점수 하나만 인용하지 않는다.
- 우리가 잰 것 (2026-12-11, `~/.cache/bloomery/specs/tongsrel/wb-report.md`): 모델 GLM-5.4(z.ai 호스팅 엔드포인트),
  하네스별 3회 인터리브, 하드 타임아웃 1800 s.
  - 중앙값 wall: tongs 1358 s, pi 1800 s, dsh 816 s. 스스로 종료한 횟수: tongs 0/3, pi 0/3, dsh 3/3.
  - 유효한 world.html이 나온 횟수: tongs 2/3, pi 2/3, dsh 3/3. 나온 월드는 모두 `check_input_ready`와 `world_lint`를
    통과했다(콘솔 오류 0). fps는 swiftshader 값이라 GPU 성능이 아니다.
  - 그날 tongs는 아직 0.0.0이었다. 이후 기본 system text와 실행 한도가 바뀌었으니 이 표를 지금 tongs의 수치로 쓰지 않는다.

### 돌리는 법

1. 프롬프트는 저장소의 특정 커밋에서 그대로 가져온다. 커밋 sha와 `prompts/prompt.md`의 sha256을 MANIFEST에 적는다.
   문구는 고치지 않는다.
2. 녹화 kit(`tools/film/kit/`)의 격리 환경은 네트워크가 막혀 있다. 프롬프트가 CDN에서 three.js를 부르면 같은 버전을
   과제 폴더에 넣고, 그 위치를 알리는 문장 하나를 붙인다. 붙였다는 사실과 버전·sha256을 MANIFEST에 적는다.
3. 기록할 것: 턴 수, 도구 호출, wall, 첫 파일이 써진 시각, 요청별 첫 토큰 시간, 디코드 tok/s(서버 카운터), 캐시
   재사용률, reasoning 토큰, `check_input_ready`·`world_lint` 출력, 콘솔 오류, 렌더 프레임(흰 화면이 아닌지는 픽셀
   분산으로 판정).
4. 결과의 생김새는 리드가 아니라 비전 라운드가 판정한다.

### 함정 (2026-12-11 실측)

- **reasoning 폭주.** 같은 하네스 안에서도 첫 파일을 쓰기 전 reasoning이 18k–128k 토큰으로 흩어졌다. 128k 캡에 걸려
  출력이 0인 run이 있었다. `thinking`/`reasoning_effort` 설정은 이걸 줄이지 못했다. 1회 결과로 하네스나 모델을 판정하지
  않는다.
- **쓰고 난 뒤 검증 헛돌기.** 파일을 다 쓴 뒤 브라우저(firefox, geckodriver)를 찾느라 shell을 20번쯤 부르며 수백 초를
  썼다. 격리 환경에는 브라우저가 없으니, 정적 검사(`node --check`)와 kit의 페이지 캡처로 검증한다고 하네스의 기본
  안내가 알려 줘야 한다.
- **턴 캡.** 24턴 캡이 헛돌기를 멈춘 유일한 장치였다. 캡을 올리면 오히려 느려질 수 있다.
- **fps.** 헤드리스 swiftshader에서 4–8 fps가 나왔다. 영상의 실시간 장면은 GPU 브라우저로 다시 찍는다.

## 한국어 짝 과제: toktape kogen

복셀 과제는 코딩 에이전트 능력을 보여 주지만 한국어는 보여 주지 않는다. 같은 테이크에서 같은 서버·모델로 toktape의
한국어 생성 suite를 함께 돌린다(사용자, 2026-12-18: "추가로 한글 테스트 같은 거 넣으면 되겠다, 요즘 toktape 통해 쓴 거").

- 위치: `~/repo-mid/toktape` `internal/kogen` (문항 `items/items.json`), 실행은 `toktape eval`의 suite `kogen`.
- 문항: 80개, 네 계열 20개씩. 한국어로 설명·작성·요약을 시킨다.
  - stay: 답이 끝까지 한국어로 머무는가(문장별 문자 집계).
  - follow: 규칙으로 확인할 수 있는 지시(개수, 단어, 형식, 끝까지 유지한 높임법)를 지키는가.
  - facts: 요약이 원문의 사실을 담고 없는 숫자를 지어내지 않는가.
  - clean: 반복 루프나 잘린 끝이 없는가. 같은 검사의 바이트 층은 health로 따로 보고한다. 깨진 바이트는 엔진 탓이라
    모델이 약해도 건강한 엔진에서는 0이어야 한다.
- 채점: 문항과 답만 보는 순수 함수. 심판 모델, 네트워크, 사람 없음. 규칙은 `testdata/golden`의 손 라벨 세트로 고정.
- 함께 돌릴 것: KMMLU(같은 `toktape eval`, 객관식). 2026-11-26 사용자 지적대로 객관식만으로는 "한국어를 잘한다"를
  보여 주지 못하니 kogen이 주 지표이고 KMMLU는 곁들인다.
- 돌리는 법: 기본값은 서버가 서빙하는 그대로(thinking 스위치를 보내지 않음), temperature 0, seed 0. 캡은
  `--max-tokens auto`(budget standard, toktape 2767b75). 카드가 suite별 정확도와 Wilson 95 % 구간, 캡에 걸린 문항을
  보여 준다. 캡에 걸린 문항이 n의 5 % 이상이면 그 행은 캡의 측정이다(* 표시). 두 엔진·모델 비교는 `--paired`
  (McNemar).
- 지난 기록: 2026-12-07 qbench16k 라운드(캡 16,384)의 kogen 결과가 `docs/bloomery/plan-triage.md`에 있다. 같은
  기록에 `toktape eval`이 테이프를 끝에만 쓴다는 함정(긴 run이 박스 리셋에 사라짐)이 적혀 있다.

## 다른 후보

### VoxelBench

- 사람 투표 리더보드. 같은 프롬프트로 만든 익명 결과 둘을 비교해 투표하고, Glicko-2로 점수를 매긴다. 표시하려면 50표가
  넘어야 한다.
- 읽은 곳: BenchLM 미러 <https://benchlm.ai/benchmarks/voxelbench> (2026-12-18, 57개 모델). 원본은
  voxelbench.ai/leaderboard라고 적혀 있으나 직접 읽지 않았다.
- 프롬프트 세트가 페이지에 공개돼 있지 않다. 그래서 우리 과제로 재현할 수 없다.
- 미러 스스로 경고한다: 점수는 VoxelBench 전체 설정(생성 도구, 지시문, reasoning 설정, 프롬프트 구성, 렌더러, 투표자)의
  점수이지, 기본 모델의 공간 추론 점수가 아니다. 인용할 때 날짜와 이 단서를 함께 적는다.

### Artificial Analysis MicroEvals

- "Voxel Kingdom": <https://artificialanalysis.ai/microevals/voxel-kingdom-1789732137877> (2026-12-18 읽음).
  포위당한 중세 도시를 복셀 디오라마로 만드는 HTML 한 장 과제. 복셀 50만 개 이상, 시드 기반 절차적 지형, 60 fps
  목표(컬링·LOD), NPC, 파괴되는 성벽, 용, 카메라·HUD·설정 블록을 요구한다.
- 점수나 판정 기준은 페이지에 없다. 모델 다섯 개의 결과물만 나란히 보인다. 웹 렌더링을 위한 시스템 프롬프트가 추가돼
  있다고 적혀 있다.
- 같은 사이트에 Three.js·복셀 MicroEval이 여럿 있다(예: "Act as an expert threejs developer and 3D technical artist").
  모두 개인이 올린 단일 프롬프트다.

### 그 밖에 (요약만 봄, 직접 읽지 않음)

- **WorldCoder-Bench** (arXiv 2606.01869): 전문가가 고른 2,026개 과제. 생성된 Three.js 세계가 물리적·행동적으로 맞게
  움직이는지 평가하고, 모델은 HTML 한 장을 낸다. 한 요약은 최고 모델이 27.8 %라고 하나 확인하지 않았다. 과제 수가 많아
  영상용이 아니라 대규모 평가용이다.
- **VoxelCodeBench** (arXiv 2604.02580): 복셀 조작 코드 생성을 난이도 세 단계로 본다. Three.js 전용이 아니다.
- **3JSBench** (<https://discourse.threejs.org/t/3jsbench-a-benchmark-for-llm-generated-three-js-objects/95137>):
  LLM이 만든 Three.js 물체(세계가 아님)를 평가한다.

## 기록

- 2026-12-11: WorldBench로 tongs·pi·dsh 비교(GLM-5.4). 위 표.
- 2026-12-14: bloomery 0.4.7 영상에서 tongs가 "Voxel Pagoda City"(gist 프롬프트)를 만드는 장면을 썼다. 개인이 올린
  단일 프롬프트이고 검사 도구가 없다.
- 2026-12-18: bloomery 0.4.9 영상의 Mistral 5 Nano + tongs 테이크를 WorldBench 프롬프트로 찍기로 했다(라운드
  film-voxel), 같은 서버로 toktape kogen과 KMMLU도 함께 잰다. 결과는 이 절에 덧붙인다.
