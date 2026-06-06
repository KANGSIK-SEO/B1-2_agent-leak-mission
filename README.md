# agent-leak-mission

`agent-leak-app`의 OOM Crash, CPU Latency, Deadlock을 Linux 프로세스 관찰 방식으로 분석한 미션 제출 저장소입니다.

이 저장소의 풀이 방식은 소스코드를 읽는 방식이 아니라, 실행 중인 프로세스의 CPU, 메모리, PID, 스레드 상태, 애플리케이션 로그를 수집한 뒤 환경변수 변경 전/후를 비교하는 방식입니다.

## 제출 파일

- `reports/mission_report.pdf`: 기존 최종 제출 PDF
- `reports/mission_report.md`: 기존 GitHub Issue 형식 보고서
- `docs/issue-oom.md`: OOM 분석 보고서
- `docs/issue-cpu.md`: CPU Spike 분석 보고서
- `docs/issue-deadlock.md`: Deadlock 분석 보고서
- `docs/non-coder-guide.md`: 코드 읽기 어려운 사람을 위한 풀이 설명
- `docs/peer-explanation-script.md`: 동료에게 설명할 때 쓰는 발표/설명 대본
- `docs/memory-tools-survey.md`: Valgrind, ASan, jemalloc, pmap, smem 조사
- `docs/scheduling-analysis.md`: 선택 과제용 스케줄링 분석

## 증거 자료

- `evidence/`: 케이스별 monitor 결과, ps/thread 출력, 실행 로그
- `logs/`: 애플리케이션 로그 원본
- `monitor.sh`: 기존 모니터링 스크립트
- `run_case.sh`: 기존 케이스 실행 스크립트
- `lab/scripts/`: 재현 하네스 보강판
- `lab/ebpf/`: 선택 과제용 eBPF/bpftrace 추적 예시
- `lab/app/`: 제공받은 x86/arm64 실행 파일

## 분석 요약

### 1. OOM Crash

메모리 사용량이 시간에 따라 계속 증가하고, `MEMORY_LIMIT`에 도달하면 `MemoryGuard`가 프로세스를 종료합니다.

핵심 증거:

- `monitor.csv`에서 RSS/MEM 증가
- 애플리케이션 로그의 `Memory limit exceeded`
- `SELF-TERMINATED` 또는 종료 코드 기록

조치:

- `MEMORY_LIMIT` 상향으로 생존 시간이 늘어나는지 Before/After 비교
- 근본 해결은 불필요한 객체 해제, 캐시 제한, 메모리 누수 수정

### 2. CPU Latency

특정 프로세스의 CPU 사용률이 급격히 상승하고, Watchdog가 CPU 과점 상태를 감지해 종료합니다.

핵심 증거:

- `monitor.csv` 또는 `ps/top`에서 CPU 상승
- 애플리케이션 로그의 `WATCHDOG`, `SIGTERM`, `CPU Threshold`
- `CPU_MAX_OCCUPY` 변경 전/후 차이

조치:

- `CPU_MAX_OCCUPY` 조정으로 종료 시점 변화 확인
- 근본 해결은 busy waiting 제거, 작업량 제한, backoff/sleep 적용

### 3. Deadlock

프로세스 PID는 살아 있지만 CPU/MEM 변화가 멈추고 로그가 `WAITING` 또는 `BLOCKED` 상태에서 더 이상 진행되지 않습니다.

핵심 증거:

- `ps`에서 PID 존재
- `ps -L` 또는 thread 로그에서 스레드 존재
- CPU/MEM 정체
- 마지막 로그의 `WAITING`, `BLOCKED`

조치:

- `MULTI_THREAD_ENABLE=false`로 변경해 멈춤 현상이 사라지는지 확인
- 근본 해결은 lock 획득 순서 통일, lock timeout, critical section 축소

## 동료 설명용 한 문장

코드를 읽어서 푼 것이 아니라, 실행 중인 프로세스를 관찰하고 환경변수 하나씩 바꿔 Before/After를 비교해서 장애 원인을 추론했습니다.

