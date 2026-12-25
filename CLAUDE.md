# CLAUDE.md

## 커밋

- 커밋 메시지는 항상 [docs/COMMIT_CONVENTION.md](docs/COMMIT_CONVENTION.md)의 Conventional Commits 규칙을 따른다.
- pre-commit 훅을 `--no-verify`로 건너뛰지 않는다. 훅이 실패하면 [docs/GIT_HOOKS.md](docs/GIT_HOOKS.md)를 본다.

## 브랜치·PR

- 브랜치를 만들거나 PR을 열고 병합할 때는 [docs/BRANCH_PR_RULES.md](docs/BRANCH_PR_RULES.md)를 따른다. 주제 하나에 브랜치 하나, PR 하나다. 지금 브랜치와 다른 주제를 맡으면 `main`에서 새 브랜치를 딴다.

## UI

- `lib/` 아래 위젯·화면 코드(색, 글자, 간격, 버튼, 대화창, 토스트, 입력창)를 만들거나 고치기 전에 [docs/DESIGN_RULES.md](docs/DESIGN_RULES.md)를 먼저 읽고, 작업 후 그 문서 9절의 점검 명령을 돌린다.
  - 4절(크기)과 7절(공용 컴포넌트)을 뺀 나머지 절은 모두 읽는다.
  - 4·7절은 화면별 명세가 길어서 필요한 줄만 읽는다. 아래 명령으로 줄 번호와 앞부분을 훑어 쓸 컴포넌트를 고르고, 고치는 화면의 파일 이름, 컴포넌트 이름, 한글 화면 이름으로도 `grep`해서 걸린 줄을 끝까지 읽는다.

    ```sh
    awk '/^## /{f=/^## [47]\./} f&&NF{print NR": "$0}' docs/DESIGN_RULES.md | cut -c1-120
    ```

## 음식 검색

- 음식 검색 결과를 바꾸는 작업(`functions/food-search.js`, `functions/food-dataset.js`, 검색 표 파일, `tool/food_dataset/`, 앱 검색 화면)을 하기 전에 [docs/food-search-rules.md](docs/food-search-rules.md)를 먼저 읽고, 작업 후 그 문서 8절의 확인(평가 세트·전후 비교·`check.js`)을 돌린다. 동작을 바꿨으면 그 문서도 같이 고친다.
