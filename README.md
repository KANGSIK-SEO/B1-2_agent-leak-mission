# agent-leak-mission

Linux 프로세스 및 시스템 리소스 트러블슈팅 미션 제출 저장소입니다.

## 제출 파일

- `reports/mission_report.pdf`: 최종 제출용 PDF
- `reports/mission_report.md`: GitHub Issue 형식의 원본 보고서
- `reports/mission_report.html`: PDF 생성을 위한 HTML

## 포함된 장애 분석

1. OOM Crash: 메모리 누수와 MemoryGuard 종료 분석
2. CPU Latency: CPU 과점유와 Watchdog 보호 종료 분석
3. Deadlock: 멀티스레드 락 대기와 프로세스 무응답 분석

## 증거 자료

- `evidence/`: 케이스별 관제 로그, 실행 로그, `ps`/스레드 출력
- `logs/`: 애플리케이션 로그 원본
- `monitor.sh`: 관제 스크립트
- `run_case.sh`: 케이스 실행 보조 스크립트
