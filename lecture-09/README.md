# Лекция 9. DevSecOps на одном образе

Ветка `lecture-09-devsecops` дополняет [лабораторную по GitOps](../README.md). Для показа есть отдельное приложение, поэтому исходники `notes` и кластер из лабораторной не требуются. Получается одна цепочка: проверки исходников → публикация кандидатов в GHCR → сканирование обеих архитектур → keyless-подпись → Kyverno admission → отчёт Trivy Operator и событие Falco.

## 1. CI и реестр

Откройте [запуски workflow](https://github.com/nocturnalq/lab-06-gitops-demo/actions?query=branch%3Alecture-09-devsecops) и откройте [проверенный запуск](https://github.com/nocturnalq/lab-06-gitops-demo/actions/runs/46501356139). В Summary выпишите две полные ссылки из строк **Signed** и **Unsigned**. Workflow публикует два варианта одного приложения. Они отличаются меткой образа, поэтому у них разные дайджесты. Подписывается только релизный дайджест после успешного сканирования обеих архитектур. CycloneDX SBOM доступен в Artifacts отдельно для каждой архитектуры.

Для отрицательного примера откройте [первый запуск](https://github.com/nocturnalq/lab-06-gitops-demo/actions/runs/46500462601). Trivy обнаружил исправимые HIGH в стандартной библиотеке Go 1.25, хотя runtime-образ собран на `scratch`. Job подписи был пропущен. В следующем коммите обновили Go и зафиксировали дайджест образа сборщика.

На форке сохраните имя ветки `lecture-09-devsecops`, включите Actions и запустите workflow пушем в эту ветку. Если после первой публикации пакет закрыт, владелец может открыть чтение пакета `<repo>-lecture09` в настройках GHCR. Для демо образ и подпись должны читаться анонимно. Содержимое образов уже публичное в исходниках. Работу workflow на PR можно показать отдельным PR в эту ветку: там есть проверки исходников, но нет записи в реестр и подписи.

## 2. Admission и отчёт по запущенному образу

Нужны работающий Docker, kind, kubectl и Helm, доступ к GitHub, GHCR и Sigstore. Команды запускайте из корня демо-репозитория. Создайте отдельный кластер.

```bash
kind create cluster --name lecture09
helm upgrade --install kyverno oci://ghcr.io/kyverno/charts/kyverno \
  --version 3.5.2 --kube-context kind-lecture09 -n kyverno --create-namespace \
  --wait --timeout 5m
```

Скопируйте ссылки из Summary в переменные. Ниже приведены дайджесты проверенного запуска. Для своего форка подставьте значения из его Summary. Файл `demo.sh` получает идентичность подписанта из имени GitHub-репозитория и проверяет оба дайджеста на API-сервере. Для форка передайте его `OWNER/REPO`.

```bash
SIGNED='ghcr.io/nocturnalq/lab-06-gitops-demo-lecture09@sha256:dea9fd73867c144b02c8fe500e8d7e5cde1aab79c6191880bc64741bab14c32f'
UNSIGNED='ghcr.io/nocturnalq/lab-06-gitops-demo-lecture09@sha256:858b900af03cff61b5baef2f2b17e0aa757012d7d1e107f1ab352f0963ec27fd'
./lecture-09/demo.sh nocturnalq/lab-06-gitops-demo "$SIGNED" "$UNSIGNED"
kubectl --context kind-lecture09 -n lecture09 port-forward deployment/lecture09 8080:8080
# В другом терминале: curl -fsS http://127.0.0.1:8080/
```

Зафиксируйте три результата: подписанный образ проходит server-side dry run, неподписанный отклоняет `trusted-workflow`, тег отклоняет `allowed-image`. Deployment с подписанным образом становится Ready. В этом примере политика намеренно применяется к Pods. При GitOps Flux может успешно отправить Deployment в API, а ReplicaSet получит `FailedCreate` при создании Pod. Смотрите события ReplicaSet и дождитесь проверок здоровья в Flux Kustomization.

```bash
helm upgrade --install trivy-operator trivy-operator \
  --repo https://aquasecurity.github.io/helm-charts --version 0.38.1 \
  --kube-context kind-lecture09 -n trivy-system --create-namespace \
  --set targetNamespaces=lecture09 --wait --timeout 5m
kubectl --context kind-lecture09 -n lecture09 get vulnerabilityreports -w
# После появления отчёта остановите watch и выполните:
kubectl --context kind-lecture09 -n lecture09 get vulnerabilityreports -o yaml
```

Отчёт обычно появляется через несколько минут. Сверьте образ в `report.artifact`, время сканирования и `report.summary`. Нулевые счётчики для минимального образа допустимы. Если отчёта нет, проверьте события и логи оператора в `trivy-system`, особенно скачивание базы и доступ к GHCR.

## 3. Runtime-событие Falco

Для modern eBPF нужна поддержка ядром Linux в среде Docker, включая BTF и BPF ring buffer. Если Falco на ноутбуке не стартует, выполните этот блок на подготовленном Linux-стенде с тем же kind-контекстом. Датчик требует расширенных прав на узле, поэтому запускается в отдельном учебном кластере.

```bash
helm upgrade --install falco falco --repo https://falcosecurity.github.io/charts \
  --version 9.2.2 --kube-context kind-lecture09 -n falco --create-namespace \
  -f lecture-09/k8s/falco-values.yaml --wait --timeout 5m
kubectl --context kind-lecture09 create ns lecture09-runtime --dry-run=client -o yaml \
  | kubectl --context kind-lecture09 apply -f -
kubectl --context kind-lecture09 -n lecture09-runtime delete job lecture09-runtime-probe --ignore-not-found
kubectl --context kind-lecture09 apply -f lecture-09/k8s/runtime-probe.yaml
kubectl --context kind-lecture09 -n lecture09-runtime wait --for=condition=complete job/lecture09-runtime-probe --timeout=120s
kubectl --context kind-lecture09 -n falco logs -l app.kubernetes.io/name=falco \
  -c falco --since=5m | grep 'Lecture 09 runtime event'
```

Job выполняет обычный `echo`. В логе Falco появляется отдельное событие о запуске shell с маркером. У Job статус Complete, поскольку Falco здесь работает как детектор. Trivy Operator сообщает о составе образа, а Falco в этом сценарии сообщает о наблюдаемом действии процесса.

## 4. Перенос в GitOps и результат практики

Для `notes` добавьте gate перед выпуском и подпись к публикующему workflow. В копии политики задайте namespace приложения, точный путь GHCR и identity workflow, который действительно подписывает образ. В Flux храните меры безопасности и Deployment в Git, установите контроллеры до применения политик и добавьте ожидание здоровья приложения. Продвигайте проверенный дайджест через PR или через отдельный канал продвижения. Если Flux автоматически следит за тегами кандидатов, он может увидеть образ до подписи. В рабочей схеме исключите такие теги из ImagePolicy.

Покажите Summary и два SBOM, отказ и разрешение admission, отчёт Trivy и событие Falco. Объясните, какой компонент остановил изменение, какой обнаружил состав уже запущенного образа и какой зафиксировал действие процесса.

Для завершения удалите учебный кластер командой `kind delete cluster --name lecture09`.
