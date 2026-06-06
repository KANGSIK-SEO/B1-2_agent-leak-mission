# [Bug] CPU Latency - CPU_MAX_OCCUPY 초과로 인한 Watchdog 종료

## 1. Description (현상 설명)

`agent-leak-app` 실행 중 특정 시점부터 CPU 사용률이 급격히 상승하고, 이후 Watchdog 보호 정책에 의해 프로세스가 종료됩니다. 로그에는 `WATCHDOG`, `SIGTERM`, `EMERGENCY ABORT` 계열 메시지가 기록될 수 있습니다.

발생 조건:

- `CPU_MAX_OCCUPY`가 낮게 설정됨
- 메모리와 멀티스레드 변수를 안정적으로 둔 상태에서 CPU 조건만 변경하여 재현 권장

## 2. Evidence & Logs (증거 자료)

실행 명령:

```bash
MEMORY_LIMIT=512 CPU_MAX_OCCUPY=10 MULTI_THREAD_ENABLE=false scripts/run_case.sh cpu
```

확인할 파일:

- `runs/cpu-*/monitor.log`
- `runs/cpu-*/app.stdout.log`
- `runs/cpu-*/app.stderr.log`
- `runs/cpu-*/ps-ef.txt`

예상되는 핵심 증거:

```text
monitor.log에서 cpu_percent가 CPU_MAX_OCCUPY보다 높게 상승
app log에서 WATCHDOG 확인
app log에서 SIGTERM 또는 emergency abort 확인
```

실측값 기록란:

```text
Before CPU_MAX_OCCUPY:
최대 CPU%:
Watchdog 로그:
종료까지 걸린 시간:
```

## 3. Root Cause Analysis (원인 분석)

CPU 사용률이 특정 프로세스에서만 급상승한다면 시스템 전체 장애보다는 `agent-leak-app` 내부의 반복 연산, 바쁜 대기, 과도한 작업 루프가 원인일 가능성이 큽니다. 이후 Watchdog 로그와 종료가 이어진다면, 이 종료는 예외 크래시가 아니라 CPU 과점 방지 정책에 따른 보호 조치로 판단할 수 있습니다.

운영체제 관점에서는 CPU를 오래 점유하는 프로세스가 있으면 다른 프로세스의 응답성이 떨어질 수 있습니다. Watchdog는 이런 상태가 일정 기준을 넘었을 때 프로세스를 종료하여 시스템 전체 영향을 줄입니다.

## 4. Workaround & Verification (조치 및 검증)

임시 조치:

```bash
MEMORY_LIMIT=512 CPU_MAX_OCCUPY=100 MULTI_THREAD_ENABLE=false scripts/run_case.sh cpu-after
```

Before/After 비교:

```text
Before: CPU_MAX_OCCUPY=10, 종료 발생 여부:
After:  CPU_MAX_OCCUPY=100, 종료 발생 여부:
Before 최대 CPU%:
After 최대 CPU%:
Before 생존 시간:
After 생존 시간:
```

검증 기준:

- `CPU_MAX_OCCUPY` 상향 후 종료가 사라지거나 늦어지면 CPU 제한이 트리거였다는 추론이 강화됨
- 단, CPU 사용률 자체가 계속 높다면 근본 해결은 아님

근본 해결 제안:

- 무한 루프 또는 과도한 busy waiting 제거
- 작업 사이에 sleep, backoff, queue 제한 적용
- CPU 집약 작업을 배치화하거나 워커 수 제한

