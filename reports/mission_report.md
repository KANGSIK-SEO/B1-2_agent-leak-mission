# 리눅스 프로세스 및 시스템 리소스 트러블슈팅 리포트

실행 환경: Docker Linux 컨테이너, `agent-leak-app-arm64`  
작업 위치: `/Users/kangsikseo/agent-leak-mission`  
수집 일시: 2026-06-01

---

# 제출 전 예상 병목지점

비개발자가 이 미션에서 가장 자주 막히는 지점은 코드 분석이 아니라 실행 환경 준비와 증거 정리다.

## 1. macOS에서 바로 실행하려는 문제

제공 파일은 Linux용 실행 파일이다. macOS 터미널에서 바로 실행하면 아키텍처가 맞아도 Linux 바이너리라 실패할 수 있다. 따라서 Docker 같은 Linux 컨테이너 안에서 실행해야 한다.

## 2. 필수 환경변수 누락

`AGENT_HOME`, `AGENT_PORT`, `AGENT_UPLOAD_DIR`, `AGENT_KEY_PATH`, `AGENT_LOG_DIR`, `MEMORY_LIMIT`, `CPU_MAX_OCCUPY`, `MULTI_THREAD_ENABLE` 중 하나라도 빠지면 장애 재현 전에 부팅 단계에서 실패할 수 있다. 이 경우 OOM, CPU, Deadlock 분석이 아니라 "실행 준비 실패"가 된다.

## 3. secret.key 파일 내용 오류

`$AGENT_HOME/api_keys/secret.key` 파일이 있어야 하고, 내용은 정확히 `agent_api_key_test`여야 한다. 파일은 있는데 내용이 다르면 인증 준비 단계에서 실패한다.

## 4. 포트 충돌

앱은 `0.0.0.0:15034`에 바인딩해야 한다. 이미 다른 프로세스가 15034 포트를 쓰고 있으면 앱이 시작되지 않는다. 이때는 장애 분석 전에 기존 프로세스를 종료하거나 깨끗한 컨테이너에서 다시 실행해야 한다.

## 5. "종료"와 "멈춤"을 구분하지 못하는 문제

OOM과 CPU 케이스는 프로세스가 종료된다. Deadlock 케이스는 프로세스가 살아 있는데 로그와 CPU/MEM 변화가 멈춘다. 따라서 Deadlock은 `ps`로 PID가 남아 있는지 확인하는 증거가 반드시 필요하다.

## 6. Before & After 증거 부족

단순히 "바꿨더니 좋아졌다"라고 쓰면 부족하다. OOM은 `MEMORY_LIMIT`, CPU는 `CPU_MAX_OCCUPY`, Deadlock은 `MULTI_THREAD_ENABLE`을 바꾸기 전후 로그를 각각 남겨야 한다.

---

# [Bug] OOM Crash - 메모리 누수로 MemoryGuard가 프로세스를 강제 종료

## 1. Description (현상 설명)

`agent-leak-app` 실행 후 시간이 지날수록 메모리 사용량이 계속 증가했고, 설정된 `MEMORY_LIMIT`을 초과하자 애플리케이션이 스스로 종료되었다.  
`MEMORY_LIMIT=80MB`에서는 약 11초 후 종료되었고, `MEMORY_LIMIT=160MB`로 올리자 약 20초까지 생존 시간이 늘어났다.

## 2. Evidence & Logs (증거 자료)

증거 파일:

- `evidence/oom_before_mem80/app.stdout.log`
- `evidence/oom_before_mem80/monitor.csv`
- `evidence/oom_after_mem160/app.stdout.log`
- `evidence/oom_after_mem160/monitor.csv`

`monitor.sh` 관제 로그 발췌 (`MEMORY_LIMIT=80MB`):

```text
2026-06-01 09:14:53,21,agent-leak-app-,2.0,0.2,16536,22144,1,SN
2026-06-01 09:14:55,21,agent-leak-app-,1.0,0.5,42224,47748,1,SN
2026-06-01 09:14:58,21,agent-leak-app-,0.5,0.8,67828,73352,1,SN
2026-06-01 09:15:01,21,agent-leak-app-,0.3,1.1,93432,98956,1,SN
```

프로그램 실행 로그 발췌 (`MEMORY_LIMIT=80MB`):

```text
2026-06-01 09:14:55,929 [INFO] [MemoryWorker] Current Heap: 50MB
2026-06-01 09:14:58,944 [INFO] [MemoryWorker] Current Heap: 75MB
2026-06-01 09:15:01,961 [INFO] [MemoryWorker] Current Heap: 100MB
2026-06-01 09:15:01,962 [CRITICAL] [MemoryGuard] Memory limit exceeded (100MB >= 80MB) / (Recommend Over 256MB)
2026-06-01 09:15:01,962 [CRITICAL] [MemoryGuard] Self-terminating process 21 to prevent system instability.
EXIT_CODE=137
```

변경 후 로그 발췌 (`MEMORY_LIMIT=160MB`):

```text
2026-06-01 09:15:24,294 [INFO] [MemoryWorker] Current Heap: 100MB
2026-06-01 09:15:27,319 [INFO] [MemoryWorker] Current Heap: 125MB
2026-06-01 09:15:30,324 [INFO] [MemoryWorker] Current Heap: 150MB
2026-06-01 09:15:33,347 [INFO] [MemoryWorker] Current Heap: 175MB
2026-06-01 09:15:33,348 [CRITICAL] [MemoryGuard] Memory limit exceeded (175MB >= 160MB) / (Recommend Over 256MB)
EXIT_CODE=137
```

## 3. Root Cause Analysis (원인 분석)

애플리케이션 내부 `MemoryWorker`가 힙 메모리에 데이터를 계속 쌓고 있으며, 일정 시점에 메모리를 해제하지 못해 사용량이 선형적으로 증가한다. `MEMORY_LIMIT`보다 현재 힙 사용량이 커지면 `MemoryGuard`가 시스템 전체 불안정을 막기 위해 프로세스를 종료한다.

Linux에서 프로세스는 실행 중 필요한 데이터를 메모리에 올린다. 정상 프로그램은 더 이상 필요 없는 메모리를 반납하지만, 누수가 있으면 메모리가 계속 쌓인다. 이 상태가 오래 지속되면 OOM 또는 애플리케이션 자체 보호 정책으로 종료될 수 있다.

## 4. Workaround & Verification (조치 및 검증)

임시 조치:

```text
Before: MEMORY_LIMIT=80
After : MEMORY_LIMIT=160
```

검증 결과:

- Before: `100MB >= 80MB` 시점에 종료, `EXIT_CODE=137`
- After: `175MB >= 160MB` 시점까지 생존 후 종료, `EXIT_CODE=137`
- 메모리 제한을 올리면 생존 시간은 늘어나지만, 메모리 증가 자체는 계속된다.

근본 해결 제안:

- 사용 완료된 객체를 즉시 해제한다.
- 캐시 크기 상한을 둔다.
- 장시간 실행 테스트에서 RSS 증가 추이를 모니터링한다.

---

# [Bug] CPU Latency - CPU 과점유로 Watchdog 보호 종료 발생

## 1. Description (현상 설명)

`CPU_MAX_OCCUPY=100`으로 실행하면 `CpuWorker`의 내부 부하 목표가 높게 잡혀 CPU 부하가 계속 상승했고, 애플리케이션 내부 보호 임계 구간인 약 50~56%에서 임계치 위반 로그가 발생하며 프로세스가 종료되었다.  
반대로 `CPU_MAX_OCCUPY=30`으로 낮추면 CPU 부하가 30% 근처에서 cooldown 상태로 들어가며 80초 제한 시간 동안 Watchdog 종료 없이 생존했다.

## 2. Evidence & Logs (증거 자료)

증거 파일:

- `evidence/cpu_before_limit100/app.stdout.log`
- `evidence/cpu_before_limit100/monitor.csv`
- `evidence/cpu_after_limit30/app.stdout.log`
- `evidence/cpu_after_limit30/monitor.csv`

프로그램 실행 로그 발췌 (`CPU_MAX_OCCUPY=100`):

```text
2026-06-01 09:17:50,785 [INFO] [CpuWorker] Started. Maximum CPU Limit: 100%
2026-06-01 09:18:12,616 [INFO] [CpuWorker] Current Load: 43.45%
2026-06-01 09:18:15,737 [INFO] [CpuWorker] Current Load: 48.14%
2026-06-01 09:18:18,857 [INFO] [CpuWorker] Current Load: 55.93%
2026-06-01 09:18:18,959 [CRITICAL] [CpuWorker] CPU Threshold Violated! (55.93%).
EXIT_CODE=143
```

관제 로그 발췌:

```text
2026-06-01 09:17:49,21,agent-leak-app-,0.0,0.2,16520,22144,1,SN
2026-06-01 09:18:09,21,agent-leak-app-,0.9,0.2,16648,23168,1,SN
2026-06-01 09:18:18,21,agent-leak-app-,0.9,0.2,16648,23168,1,SN
2026-06-01 09:18:19,-,/app/agent-leak-app-arm64,PROCESS_NOT_FOUND,-,-,-,-,-
```

변경 후 로그 발췌 (`CPU_MAX_OCCUPY=30`):

```text
2026-06-01 09:23:17,635 [INFO] [CpuWorker] Current Load: 21.67%
2026-06-01 09:23:19,755 [INFO] [CpuWorker] Peak reached (30.00%). Starting cooldown...
2026-06-01 09:23:20,768 [INFO] [CpuWorker] Current Load: 30.00%
2026-06-01 09:23:41,610 [INFO] [CpuWorker] Cooldown complete (5.00%). Resuming load increase...
EXIT_CODE=124
```

`EXIT_CODE=124`는 `timeout 80`에 의해 테스트가 종료되었다는 뜻이다. 즉, 애플리케이션 내부 Watchdog 종료가 아니라 실험 제한 시간 도달이다.

## 3. Root Cause Analysis (원인 분석)

CPU 부하 생성 로직이 `CPU_MAX_OCCUPY=100` 설정에서 과도하게 상승했고, 애플리케이션 내부 보호 정책이 55.93%를 위험 구간으로 판단하여 종료했다. 여기서 `CPU_MAX_OCCUPY`는 실험에서 부하를 어디까지 올릴지 정하는 설정값이고, 로그에 나타난 55.93%는 실제 실행 중 Watchdog이 위험하다고 판단한 관측값이다. 이는 시스템 전체 장애가 아니라 특정 프로세스의 CPU 점유가 높아져 응답 지연을 만들 수 있는 상황이다.

Linux 스케줄러는 CPU 시간을 여러 프로세스에 나누어 준다. 한 프로세스가 CPU를 오래 점유하면 다른 프로세스가 실행될 차례를 늦게 받으므로 서비스 응답이 느려질 수 있다. Watchdog은 이런 상태가 커지기 전에 프로세스를 종료하거나 부하를 낮추는 보호 장치다.

## 4. Workaround & Verification (조치 및 검증)

임시 조치:

```text
Before: CPU_MAX_OCCUPY=100
After : CPU_MAX_OCCUPY=30
```

검증 결과:

- Before: `Current Load: 55.93%` 이후 `CPU Threshold Violated`, `EXIT_CODE=143`
- After: 30% 도달 시 cooldown 수행, 테스트 제한 시간 80초까지 Watchdog 종료 없음, `EXIT_CODE=124`

근본 해결 제안:

- CPU 집약 작업에 rate limit 또는 sleep/yield를 넣는다.
- 긴 계산 작업은 큐 기반 비동기 처리로 분리한다.
- 실제 서버에서는 `top`, `pidstat`, `ps`로 프로세스별 CPU 사용량을 지속 관측한다.

---

# [Bug] Deadlock - 멀티스레드 자원 경쟁으로 프로세스 무응답

## 1. Description (현상 설명)

`MULTI_THREAD_ENABLE=true`로 실행하면 프로세스는 종료되지 않고 PID가 유지되지만, 로그가 `WAITING ... BLOCKED`에서 멈추고 CPU/MEM 변화도 거의 없는 무응답 상태가 지속된다.  
`MULTI_THREAD_ENABLE=false`로 변경하면 스레드 작업이 순차적으로 완료되고 Deadlock 로그가 발생하지 않는다.

## 2. Evidence & Logs (증거 자료)

증거 파일:

- `evidence/deadlock_before_true/app.stdout.log`
- `evidence/deadlock_before_true/monitor.csv`
- `evidence/deadlock_before_true/ps.txt`
- `evidence/deadlock_after_false/app.stdout.log`

마지막 실행 로그 발췌 (`MULTI_THREAD_ENABLE=true`):

```text
2026-06-01 09:21:29,274 [INFO] [AgentWorker][Worker-Thread-1] LOCK ACQUIRED: [Shared_Memory_A]. (Holding...)
2026-06-01 09:21:29,274 [INFO] [AgentWorker][Worker-Thread-2] LOCK ACQUIRED: [Socket_Pool_B]. (Holding...)
2026-06-01 09:21:31,291 [INFO] [AgentWorker][Worker-Thread-1] Need resource [Socket_Pool_B] to finish job.
2026-06-01 09:21:31,291 [INFO] [AgentWorker][Worker-Thread-2] Need resource [Shared_Memory_A] to write logs.
2026-06-01 09:21:31,292 [INFO] [AgentWorker][Worker-Thread-1] WAITING for [Socket_Pool_B]... (Status: BLOCKED)
2026-06-01 09:21:31,293 [INFO] [AgentWorker][Worker-Thread-2] WAITING for [Shared_Memory_A]... (Status: BLOCKED)
EXIT_CODE=124
```

PID 존재 증거 (`ps -ef` 발췌):

```text
501         13    11  0 09:21 ?        00:00:00 /app/agent-leak-app-arm64
501         21    13  0 09:21 ?        00:00:00 /app/agent-leak-app-arm64
```

CPU/MEM 정체 증거 (`monitor.csv` 발췌):

```text
2026-06-01 09:21:53,21,agent-leak-app-,0.0,0.2,16536,169728,3,SNl
2026-06-01 09:22:03,21,agent-leak-app-,0.0,0.2,16536,169728,3,SNl
2026-06-01 09:22:13,21,agent-leak-app-,0.0,0.2,16536,169728,3,SNl
2026-06-01 09:22:23,21,agent-leak-app-,0.0,0.2,16536,169728,3,SNl
```

변경 후 로그 발췌 (`MULTI_THREAD_ENABLE=false`):

```text
2026-06-01 09:23:04,371 [INFO] [Thread-A] Task Started. Calculating... (20%)
2026-06-01 09:23:04,579 [INFO] [Thread-A] Task Completed. (100%)
2026-06-01 09:23:04,632 [INFO] [Thread-B] Task Started. Calculating... (20%)
2026-06-01 09:23:04,841 [INFO] [Thread-B] Task Completed. (100%)
2026-06-01 09:23:04,894 [INFO] [Thread-C] Task Started. Calculating... (20%)
2026-06-01 09:23:05,102 [INFO] [Thread-C] Task Completed. (100%)
2026-06-01 09:23:05,154 [INFO] [Scheduler] All tasks completed.
```

## 3. Root Cause Analysis (원인 분석)

`Worker-Thread-1`은 `Shared_Memory_A`를 잡은 상태에서 `Socket_Pool_B`를 기다리고, `Worker-Thread-2`는 `Socket_Pool_B`를 잡은 상태에서 `Shared_Memory_A`를 기다린다. 두 스레드 모두 이미 가진 자원을 놓지 않고 상대 자원을 기다리므로 순환 대기가 발생한다.

Deadlock의 4대 조건 중 다음 조건이 동시에 만족된다.

- 상호 배제: 자원은 한 번에 하나의 스레드만 사용할 수 있다.
- 점유 대기: 각 스레드는 하나의 자원을 잡은 채 다른 자원을 기다린다.
- 비선점: 다른 스레드가 잡은 자원을 강제로 빼앗지 못한다.
- 순환 대기: Thread-1은 B를, Thread-2는 A를 기다리는 원형 구조가 된다.

## 4. Workaround & Verification (조치 및 검증)

임시 조치:

```text
Before: MULTI_THREAD_ENABLE=true
After : MULTI_THREAD_ENABLE=false
```

검증 결과:

- Before: 마지막 로그가 `WAITING ... BLOCKED`에서 멈춤, CPU 0.0%, MEM 0.2%로 정체, PID 유지
- After: Thread-A, B, C가 순차 완료되고 `[Scheduler] All tasks completed.` 로그 확인

근본 해결 제안:

- 모든 스레드가 같은 순서로 락을 획득하도록 통일한다.
- 락 획득에 timeout을 둔다.
- 하나의 작업이 여러 락을 오래 잡지 않도록 critical section을 줄인다.

---

# 문제 단어 쉬운 설명

## Linux

서버에서 많이 쓰는 운영체제다. Windows나 macOS처럼 컴퓨터를 움직이게 하는 기본 시스템이라고 보면 된다.

## OS

Operating System의 줄임말이다. 컴퓨터 자원인 CPU, 메모리, 파일, 네트워크를 관리하는 기본 프로그램이다.

## Process

실행 중인 프로그램이다. `agent-leak-app`을 실행하면 Linux 입장에서는 하나의 프로세스가 생긴다.

## PID

Process ID의 줄임말이다. 실행 중인 프로세스에 붙는 번호다. 사람에게 주민등록번호나 학번이 있듯, Linux는 PID로 프로세스를 구분한다.

## Thread

프로세스 안에서 동시에 움직이는 작은 실행 단위다. 한 프로그램 안에 여러 작업자가 있는 구조라고 생각하면 쉽다.

## Memory

프로그램이 실행 중 임시로 데이터를 올려두는 공간이다. 책상 위 작업 공간과 비슷하다.

## Memory Leak

프로그램이 메모리를 쓰고 나서 치우지 않는 문제다. 계속 쌓이면 책상이 꽉 차듯 서버 메모리가 부족해진다.

## OOM

Out Of Memory의 줄임말이다. 메모리가 부족한 상태다. 심하면 프로세스가 강제로 종료된다.

## CPU

컴퓨터의 계산 담당 부품이다. 프로그램 실행, 계산, 요청 처리 같은 일을 한다.

## CPU Spike

CPU 사용량이 갑자기 확 올라가는 현상이다. 특정 프로그램이 계산을 너무 많이 하면 다른 작업이 느려질 수 있다.

## Latency

응답 지연 시간이다. 버튼을 눌렀는데 결과가 늦게 오는 시간이 길어지면 latency가 높다고 말한다.

## Deadlock

두 작업이 서로 상대방이 가진 것을 기다리느라 아무것도 못 하고 멈춘 상태다.

## Lock

여러 스레드가 같은 자원을 동시에 건드리지 못하게 잠그는 장치다. 잘 쓰면 안전하지만, 잘못 쓰면 Deadlock이 생긴다.

## Watchdog

프로그램이 위험한 상태인지 지켜보다가 문제가 커지기 전에 종료하거나 보호 조치를 하는 감시 장치다.

## Environment Variable

프로그램 실행 전에 주는 설정값이다. 이번 미션에서는 `MEMORY_LIMIT`, `CPU_MAX_OCCUPY`, `MULTI_THREAD_ENABLE`이 대표적이다.

## monitor.sh

프로세스의 CPU, 메모리, 스레드 수 같은 상태를 주기적으로 기록하는 관제 스크립트다.

## ps / top

Linux에서 실행 중인 프로세스를 확인하는 명령어다. `ps`는 순간 캡처, `top`은 실시간 현황판에 가깝다.

## SIGTERM

프로세스에게 "종료해라"라고 보내는 신호다. 이번 CPU 케이스의 `EXIT_CODE=143`은 SIGTERM 계열 종료로 해석할 수 있다.

## EXIT_CODE

프로그램이 끝날 때 남기는 종료 번호다. `0`은 보통 정상 종료, 그 외 값은 오류나 외부 종료를 의미한다.

## Before & After

설정 변경 전과 변경 후를 비교하는 방식이다. 장애 분석에서는 "무엇을 바꿨더니 결과가 어떻게 달라졌는가"가 중요하다.
