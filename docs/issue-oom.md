# [Bug] OOM Crash - MEMORY_LIMIT 초과로 인한 MemoryGuard 자기 종료

## 1. Description (현상 설명)

`agent-leak-app` 실행 중 시간이 지날수록 프로세스의 메모리 사용량이 증가하고, 설정된 `MEMORY_LIMIT`에 도달하면 프로그램이 스스로 종료됩니다. 종료 직전 로그에는 `Memory limit exceeded` 또는 `SELF-TERMINATED` 계열 메시지가 기록됩니다.

발생 조건:

- `AGENT_PORT=15034`
- `MEMORY_LIMIT`이 낮게 설정됨
- `MULTI_THREAD_ENABLE=false`로 다른 변수를 줄인 상태에서 재현 권장

## 2. Evidence & Logs (증거 자료)

실행 명령:

```bash
MEMORY_LIMIT=50 CPU_MAX_OCCUPY=90 MULTI_THREAD_ENABLE=false scripts/run_case.sh oom
```

확인할 파일:

- `runs/oom-*/monitor.log`
- `runs/oom-*/app.stdout.log`
- `runs/oom-*/app.stderr.log`
- `runs/oom-*/exit-status.txt`

예상되는 핵심 증거:

```text
monitor.log에서 rss_kb 또는 mem_percent가 시간에 따라 계속 증가
app log에서 Memory limit exceeded 확인
app log에서 SELF-TERMINATED 확인
```

실측값 기록란:

```text
Before MEMORY_LIMIT:
종료 직전 RSS:
종료 직전 MEM%:
종료 로그:
종료까지 걸린 시간:
```

## 3. Root Cause Analysis (원인 분석)

관찰된 메모리 증가 패턴은 프로그램이 실행 중 할당한 데이터를 충분히 해제하지 못해 메모리 사용량이 누적되는 상황으로 해석할 수 있습니다. 설정된 `MEMORY_LIMIT`에 도달하면 애플리케이션 내부 보호 정책인 MemoryGuard가 시스템 불안정을 막기 위해 자기 종료를 수행한 것으로 판단됩니다.

운영체제 관점에서는 프로세스의 RSS가 계속 증가하고, 다른 리소스보다 메모리만 지속적으로 상승한다는 점이 핵심입니다. 단순한 일시적 부하라면 메모리 사용량이 다시 내려가야 하지만, OOM 유형에서는 증가 추세가 유지됩니다.

## 4. Workaround & Verification (조치 및 검증)

임시 조치:

```bash
MEMORY_LIMIT=512 CPU_MAX_OCCUPY=90 MULTI_THREAD_ENABLE=false scripts/run_case.sh oom-after
```

Before/After 비교:

```text
Before: MEMORY_LIMIT=50, 종료 발생 여부:
After:  MEMORY_LIMIT=512, 종료 발생 여부:
Before 생존 시간:
After 생존 시간:
```

검증 기준:

- `MEMORY_LIMIT` 상향 후 동일 시간 동안 종료가 발생하지 않거나 종료 시점이 늦어지면 임시 완화 성공
- 단, 메모리 증가 자체가 계속된다면 근본 해결은 아님

근본 해결 제안:

- 장시간 보관되는 리스트, 캐시, 큐 데이터를 주기적으로 정리
- 요청 처리 후 불필요한 객체 참조 제거
- 개발 단계에서 Valgrind, ASan, jemalloc profiling 등으로 누수 위치 분석

