# Liquid Silhouette — 작업 인수인계 문서

웹캠 앞에 선 사람의 **실루엣만** 뽑아, 그 몸이 검은 액체 금속처럼 **끊임없이 녹아 흘러내리는** 실시간 영상을 만드는 TouchDesigner 작품입니다. 화면에는 사람의 실제 얼굴·옷 색이 나오지 않습니다. 웹캠은 '몸의 윤곽'을 얻는 데만 쓰입니다.

![출력 예시](docs/preview.jpg)

---

## 1. 한눈에 보기

| 항목 | 내용 |
|---|---|
| 툴 | TouchDesigner 2025.33230 (Windows) |
| 입력 | 웹캠 1대 |
| 출력 | 1280×720, 60fps 목표 (`/project1/out1`) |
| 인물 분리 | MediaPipe TouchDesigner 플러그인 (RTX 그래픽카드 필요 없음) |
| 테스트 환경 | GTX 980, 웹캠 "Streaming Webcam" |
| 조작 | `/project1/controls` 노드의 슬라이더 |

---

## 2. 어떻게 작동하나 (작가용 설명)

영상은 다섯 단계를 거칩니다. 각 단계는 TouchDesigner 네트워크에서 왼쪽에서 오른쪽으로 놓여 있습니다.

```
 웹캠
  │
  ▼
① 인물 분리  ─  MediaPipe가 사람 영역을 흰색, 배경을 검은색으로 만든 '마스크'를 만든다
  │              (mask → mask_lag : 윤곽이 떨리지 않도록 시간적으로 부드럽게)
  ▼
② 액체 채우기 ─  마스크 안을 실제 얼굴 대신 천천히 움직이는 '염료 무늬'로 채운다
  │              (person_glsl)
  ▼
③ 녹아내림   ─  매 프레임 이전 화면을 아래로 조금씩 끌어내리고, 그 위에 현재 몸을 얇게 덧칠한다.
  │              세로 줄마다 속도가 달라 '흘러내리는 가닥'이 생긴다  (melt_fb ↔ melt_sim 피드백 루프)
  ▼
④ 액체 질감  ─  흐려진 형태로 표면의 굴곡을 계산하고, 가상의 사진 스튜디오 조명을 반사시켜
  │              광택 있는 액체 금속처럼 보이게 한다  (melt_blur, melt_blur_wide → liquid_look)
  ▼
⑤ 마무리     ─  블룸(빛 번짐), 배경 그라데이션, 비네팅, 필름 그레인, 색수차  (bloom → grade)
  │
  ▼
 out1  (최종 출력)
```

**핵심 아이디어는 ③의 피드백 루프**입니다. 몸이 '녹는' 것이 아니라, 몸을 매 프레임 조금씩만 찍어 두고(Body Solidity) 이미 찍힌 것들이 중력처럼 아래로 흘러내리면서 사라지게(Decay) 만든 것입니다. 그래서 가만히 있으면 몸이 계속 흘러내리고, 움직이면 지나간 자리에 액체 자국이 남습니다.

---

## 3. 처음 설치하기

### 3-1. 준비물
- Windows 10/11 + TouchDesigner 2025.33230 이상 (무료 Non-Commercial 라이선스로 동작, 해상도 상한 1280×1280)
- 웹캠
- 인터넷 (MediaPipe 첫 실행 시 필요)

### 3-2. 순서
1. 이 저장소를 내려받습니다.
   ```
   git clone https://github.com/joonhyungbae/liquid-silhouette.git
   ```
2. 폴더 안에서 **`setup.ps1`** 을 실행해 외부 구성요소를 받습니다. (약 180MB)
   ```
   powershell -ExecutionPolicy Bypass -File setup.ps1
   ```
   - `td/mediapipe/` : MediaPipe TouchDesigner 플러그인
   - `td/mcp_webserver_base.tox`, `td/modules/` : Claude Code가 TouchDesigner를 조작할 때 쓰는 MCP 연결 부품
3. **`bootstrap.toe`** 를 TouchDesigner로 엽니다. (MCP 연결 부품만 들어 있는 빈 프로젝트)
4. TouchDesigner 화면 아래쪽 Textport(Alt+T)에 다음 한 줄을 입력합니다.
   ```python
   exec(open(project.folder + '/td/build_network.py').read())
   ```
   MediaPipe를 불러오고, 웹캠을 연결하고, 전체 네트워크를 자동으로 만듭니다.
5. 웹캠 권한 창이 뜨면 허용하고, 몇 초 기다리면 `out1`에 결과가 나옵니다.
6. **File > Save As** 로 `liquid_silhouette.toe` 이름으로 저장합니다.

> 왜 완성된 .toe 파일이 저장소에 없나요?
> MediaPipe 모델이 프로젝트 파일 안에 통째로 들어가서 .toe가 약 190MB가 됩니다. GitHub에 올릴 수 없는 크기라, 대신 **빈 프로젝트 + 빌드 스크립트**로 언제든 똑같이 다시 만들 수 있게 해 두었습니다.

### 3-3. 웹캠이 여러 대일 때
`/project1/MediaPipe` 를 선택 → 파라미터 창의 **Webcam** 메뉴에서 고릅니다. 바꾼 뒤에는 같은 창의 **Reset** 을 한 번 누르세요.

---

## 4. 조작하기 — `/project1/controls`

`controls` 노드를 클릭하면 파라미터 창에 4개 페이지가 있습니다. 공연·설치 중에는 이 슬라이더만 만지면 됩니다.

### Melt — 녹는 방식
| 슬라이더 | 하는 일 | 팁 |
|---|---|---|
| **Body Solidity** | 매 프레임 몸을 얼마나 진하게 찍는가 | 낮을수록 몸이 더 녹아 없어짐. 1에 가까우면 몸이 단단하게 유지되고 아래로만 흘러내림 |
| **Fall Speed** | 흘러내리는 속도 | 0.002 느릿한 꿀 / 0.008 물처럼 |
| **Drip Variation** | 가닥마다 속도 차이 | 높을수록 몇 줄기만 길게 늘어짐 |
| **Strand Frequency** | 가닥의 가늘기 | 높을수록 가늘고 촘촘한 줄기 |
| **Decay** | 흘러내린 액체가 남는 시간 | 1에 가까울수록 오래 남음 (0.999는 화면이 금방 가득 참) |
| **Viscosity** | 끈적함 (흘러내릴 때 번지는 정도) | |
| **Gravity Bias** | 아래로 갈수록 빨라지는 정도 | |
| **Wobble** | 흐를 때 좌우 흔들림 | |
| **Mask Low / High** | 실루엣 경계를 얼마나 엄격하게 자를지 | 배경이 묻어나면 Mask Low를 올림 |
| **Mask Smoothing** | 윤곽 떨림 제거 | 높으면 부드럽지만 움직임이 살짝 늦게 따라옴 |
| **Reset Melt** (버튼) | 쌓인 액체를 모두 지움 | 관객이 바뀔 때 |

### Surface — 표면 형태
| 슬라이더 | 하는 일 |
|---|---|
| **Volume (Bulge)** | 몸이 두툼하게 부풀어 보이는 정도 |
| **Surface Ripple** | 표면의 잔물결. 높이면 구겨진 호일처럼 됨 |
| **Surface Smoothness** | 표면 굴곡을 얼마나 넓게 보고 계산할지. 높을수록 매끈 |
| **Goo Blur / Volume Blur** | 경계의 끈적한 둥글림 / 부피감의 크기 |
| **Edge Threshold / Softness** | 액체 경계선 위치와 부드러움 |
| **Dye Pattern Scale / Contrast** | 몸 안을 채우는 무늬의 크기와 대비 |
| **Photo Mix** | 0 = 실제 모습 없음(기본). 올리면 실제 얼굴이 액체 속에 섞여 나옴 |

### Material — 재질
| 슬라이더 | 하는 일 |
|---|---|
| **Metalness** | 0.2 검은 잉크 같은 액체(기본) / 0.6 이상 은빛 크롬 |
| **Reflection Intensity** | 반사광 밝기 |
| **Softbox Sharpness** | 반사되는 조명 경계의 선명도 |
| **Light Rotation** | 가상 조명 방향 회전 |
| **Iridescence** | 가장자리의 기름막 같은 무지개빛 |
| **Liquid Body / Reflection Tint** | 액체 몸통 색 / 반사광 색 |

### Post — 마무리
Exposure, Bloom, Vignette, Film Grain, Chromatic Aberration, Backlight Glow, 배경 위/아래 색.

### 룩 레시피
| 느낌 | 바꿀 값 |
|---|---|
| **검은 잉크 (기본)** | Metalness 0.22, Reflection 1.3 |
| **은빛 수은** | Metalness 0.7, Reflection Tint 흰색, Liquid Body 회색(0.3), Bloom 0.5 |
| **금빛 용암** | Reflection Tint (1.0, 0.7, 0.35), Liquid Body (0.25, 0.05, 0.0), Backlight 0.5 |
| **급격히 녹아내림** | Body Solidity 0.1, Fall Speed 0.008, Decay 0.998 |
| **조각상처럼 서서히** | Body Solidity 0.8, Fall Speed 0.002, Drip Variation 1.0 |

조정한 값은 프로젝트(.toe)를 저장하면 함께 저장되고, 빌드 스크립트를 다시 실행해도 **현재 값이 유지**됩니다. 새로 설치할 때의 기본값 자체를 바꾸고 싶다면 `td/build_network.py` 위쪽 `PAGES` 목록의 숫자를 고치세요.

---

## 5. 파일 구조

```
liquid-silhouette/
├─ HANDOFF.md              이 문서
├─ bootstrap.toe           MCP 연결 부품만 든 빈 프로젝트 (시작점)
├─ setup.ps1               외부 구성요소 다운로드
├─ .mcp.json               Claude Code ↔ TouchDesigner 연결 설정
├─ docs/preview.jpg
└─ td/
   ├─ build_network.py     네트워크 전체를 만드는 스크립트 (슬라이더 목록·기본값도 여기)
   └─ shaders/             화면을 실제로 그리는 GLSL 셰이더
      ├─ mask_lag.glsl         ① 윤곽 떨림 제거
      ├─ person_premult.glsl   ② 실루엣에 염료 무늬 채우기
      ├─ melt_sim.glsl         ③ 녹아내림 시뮬레이션 (핵심)
      ├─ liquid_look.glsl      ④ 액체 금속 질감, 스튜디오 반사
      └─ grade.glsl            ⑤ 배경·톤매핑·비네팅·그레인
```

`setup.ps1` 실행 후 생기는 `td/mediapipe/`, `td/modules/` 등과 작업용 `liquid_silhouette.toe` 는 git에 올리지 않습니다.

---

## 6. 고치고 발전시키기

### 셰이더 직접 수정
`td/shaders/*.glsl` 파일을 텍스트 에디터로 고치고 저장하면 **TouchDesigner에 즉시 반영**됩니다 (Text DAT가 파일과 동기화되어 있음). 오류가 나면 해당 GLSL 노드에 빨간 표시가 뜨고, 노드를 선택해 Info 창에서 오류 내용을 볼 수 있습니다.

### 노드 구조나 슬라이더 추가
`td/build_network.py` 를 고친 뒤 3-2의 4번 한 줄을 다시 실행하세요. 이 스크립트가 만든 노드만 지우고 다시 만들기 때문에 MediaPipe나 다른 작업은 건드리지 않습니다. 슬라이더를 추가하려면 파일 위쪽 `PAGES` 목록에 한 줄 넣고, 셰이더에 넘길 때는 `C('이름')` 으로 연결합니다.

> 네트워크 에디터에서 손으로 노드를 추가해도 됩니다. 단, 빌드 스크립트를 다시 실행하면 스크립트가 관리하는 이름의 노드(`melt_sim`, `grade` 등)는 새로 만들어지니, 직접 만든 노드는 다른 이름을 쓰세요.

### Claude Code로 작업하기 (선택)
이 작품은 Claude Code가 TouchDesigner MCP로 TouchDesigner를 직접 조작하며 만들었습니다. 같은 방식으로 이어서 작업하려면:
1. TouchDesigner에서 프로젝트를 열어 둡니다 (`mcp_webserver_base` 노드가 들어 있어야 함 — 포트 9981).
2. 이 폴더에서 Claude Code를 실행하면 `.mcp.json` 설정으로 자동 연결됩니다 (처음에 MCP 서버 승인 필요, Node.js 필요).
3. "흘러내리는 속도를 소리에 반응하게 해줘" 처럼 말로 요청하면 됩니다.

### 발전 아이디어
- **바닥 웅덩이**: 흘러내린 액체가 화면 아래에 고여 퍼지게
- **움직임 반응**: 빨리 움직일수록 더 녹거나 튀게 (MediaPipe 포즈 데이터 활용)
- **사운드 반응**: Audio Device In CHOP → Fall Speed / Surface Ripple 에 연결
- **유체 시뮬레이션**: [touchFluid](https://github.com/kamindustries/touchFluid) (MIT) 의 유체 솔버를 ③ 대신 사용하면 더 물리적인 흐름 가능

---

## 7. 문제 해결

| 증상 | 확인할 것 |
|---|---|
| 화면이 검기만 함 | `/project1/video` 에 웹캠 영상이 나오는지. 안 나오면 MediaPipe의 Webcam 메뉴 확인 후 Reset |
| 영상에 뼈대·박스가 그려짐 | MediaPipe 파라미터에서 Show Overlays 끄고 Reset |
| 배경 사람도 액체로 나옴 | MediaPipe가 모든 사람을 잡기 때문. Mask Low 올리기, 또는 뒤쪽 사람이 화면에 안 들어오게 배치 |
| 윤곽이 깜빡임 | Mask Smoothing 올리기, 조명을 밝고 고르게 |
| 프레임이 떨어짐 | Volume Blur 낮추기, 다른 프로그램 종료. MediaPipe 의 사용하지 않는 감지(얼굴·손·포즈 등)가 꺼져 있는지 확인 |
| 화면이 액체로 가득 참 | Decay 낮추기 또는 Reset Melt |
| 셰이더 수정이 반영 안 됨 | 해당 `*_pixel` Text DAT 의 Sync to File 이 켜져 있는지 |

---

## 8. 크레딧과 라이선스

- **MediaPipe TouchDesigner** — Torin Blankensmith, [torinmb/mediapipe-touchdesigner](https://github.com/torinmb/mediapipe-touchdesigner) (MIT). 인물 분리에 사용.
- **TouchDesigner MCP** — [8beeeaaat/touchdesigner-mcp](https://github.com/8beeeaaat/touchdesigner-mcp) (MIT). Claude Code ↔ TouchDesigner 연결.
- 참고한 기법: Torin Blankensmith의 [배경 제거 + 웹캠 피드백 튜토리얼](https://derivative.ca/community-post/tutorial/background-removal-and-custom-webcam-effects-touchdesigner-tutorial/65790), 피드백 + Displace 드립 기법, [touchFluid](https://github.com/kamindustries/touchFluid).
- 셰이더(`td/shaders/`)와 빌드 스크립트는 이 프로젝트에서 새로 작성했습니다.
