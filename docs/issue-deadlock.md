# [Bug] Deadlock - MULTI_THREAD_ENABLE=true 환경에서 프로세스 무응답

## 1. Description (현상 설명)

`agent-leak-app` 실행 후 프로세스 PID는 계속 존재하지만 CPU와 메모리 변화가 거의 없고, 프로그램 로그도 특정 지점 이후 더 이상 진행되지 않는 무응답 상태가 발생합니다. 마지막 로그가 `WAITING`, `BLOCKED`, `lock`, `mutex` 계열이라면 Deadlock 가능성이 높습니다.

발생 조건:

- `MULTI_THREAD_ENABLE=true`
- 메모리와 CPU 제한은 비교적 넉넉하게 설정

## 2. Evidence & Logs (증거 자료)

실행 명령:

```bash
MEMORY_LIMIT=512 CPU_MAX_OCCUPY=90 MULTI_THREAD_ENABLE=true scripts/run_case.sh deadlock
```

확인할 파일:

- `runs/deadlock-*/monitor.log`
- `runs/deadlock-*/threads.log`
- `runs/deadlock-*/ps-ef.txt`
- `runs/deadlock-*/ps-L.txt`
- `runs/deadlock-*/app.stdout.log`
- `runs/deadlock-*/app.stderr.log`

예상되는 핵심 증거:

```text
ps-ef.txt에서 agent-leak-app PID가 존재
monitor.log에서 CPU/MEM 변화가 거의 멈춤
threads.log 또는 ps-L.txt에서 스레드는 존재
app log 마지막 부분에서 WAITING 또는 BLOCKED 확인
```

실측값 기록란:

```text
PID:
멈춘 시각:
멈춘 뒤 CPU%:
멈춘 뒤 RSS:
마지막 로그:
스레드 상태:
```

## 3. Root Cause Analysis (원인 분석)

Deadlock은 프로세스가 죽은 상태가 아니라, 살아 있지만 더 이상 앞으로 진행하지 못하는 상태입니다. 멀티스레드 환경에서 스레드 A가 스레드 B의 자원을 기다리고, 스레드 B도 다시 A 또는 다른 스레드의 자원을 기다리면 순환 대기가 만들어집니다.

Deadlock의 4가지 조건은 다음과 같습니다.

- Mutual Exclusion: 한 번에 하나의 스레드만 자원을 사용할 수 있음
- Hold and Wait: 자원을 가진 채 다른 자원을 기다림
- No Preemption: 다른 스레드의 자원을 강제로 빼앗을 수 없음
- Circular Wait: 서로가 서로의 자원을 순환해서 기다림

이번 케이스에서는 PID가 남아 있고 CPU/MEM 변화가 멈추며 로그가 대기 상태에서 멈추므로, 스레드 간 자원 경쟁으로 인한 교착상태로 추론할 수 있습니다.

## 4. Workaround & Verification (조치 및 검증)

임시 조치:

```bash
MEMORY_LIMIT=512 CPU_MAX_OCCUPY=90 MULTI_THREAD_ENABLE=false scripts/run_case.sh deadlock-after
```

Before/After 비교:

```text
Before: MULTI_THREAD_ENABLE=true, 무응답 발생 여부:
After:  MULTI_THREAD_ENABLE=false, 무응답 발생 여부:
Before 마지막 로그:
After 마지막 로그:
Before 스레드 수:
After 스레드 수:
```

검증 기준:

- `MULTI_THREAD_ENABLE=false`에서 무응답이 사라지면 멀티스레드 자원 경쟁이 원인이라는 판단이 강화됨
- 단, 단일 스레드 전환은 성능 저하를 만들 수 있으므로 임시 회피책으로 보는 것이 적절함

근본 해결 제안:

- 모든 스레드에서 잠금 획득 순서를 통일
- lock timeout 적용
- 긴 작업 중 공유 lock 보유 시간 단축
- 교착 감지 로그 추가

