# Video Frame Extractor

Solução serverless para processamento de vídeos usando AWS Lambda + S3. Recebe vídeos via upload no S3, extrai frames a 1 fps usando FFmpeg, compacta em ZIP e disponibiliza para download.

## Arquitetura

```
S3 PUT (input/) ──> Lambda (Java 17 + FFmpeg Layer) ──> S3 (output/*.zip)
                         │
                    ProcessVideoUseCase
                    ├─ StorageGateway (S3)
                    ├─ FrameExtractorGateway (FFmpeg via ProcessBuilder)
                    └─ ZipGateway (java.util.zip)
```

**Clean Architecture**: Domain (entities, exceptions) → Application (use cases, gateway interfaces) → Infrastructure (Lambda handler, S3 SDK, FFmpeg, config)

## Estrutura do Projeto

```
processamento-videos/
├── video-frame-extractor/          # Projeto Maven (Java 17)
│   ├── pom.xml
│   └── src/main/java/com/gustavo/videoframe/
│       ├── domain/                 # Entidades e exceções
│       ├── application/            # Use cases e interfaces de gateway
│       └── infrastructure/         # Handler Lambda, gateways S3/FFmpeg/Zip, config
├── ffmpeg-layer/
│   └── build-layer.sh              # Build do Lambda Layer com FFmpeg estático
├── scripts/
│   ├── common.sh                   # Variáveis e funções compartilhadas
│   ├── 01-create-infra.sh          # Cria bucket S3 + publica Lambda Layer
│   ├── 02-build-and-deploy.sh      # Build Maven + deploy Lambda + trigger S3
│   ├── 03-generate-test-video.sh   # Gera vídeos de teste com ffmpeg
│   ├── 04-upload-and-monitor.sh    # Upload + polling output + CloudWatch logs
│   └── 05-cleanup.sh              # Remove todos os recursos AWS
├── test-videos/                    # Diretório para vídeos gerados
└── README.md
```

## Pré-requisitos

- Java 17+ e Maven
- AWS CLI configurado com credenciais válidas
- FFmpeg instalado localmente (para gerar vídeos de teste)
- Conta AWS com a role `LabRole` disponível

## Configuração

As variáveis de configuração estão em `scripts/common.sh`:

| Variável | Valor | Descrição |
|----------|-------|-----------|
| `AWS_REGION` | us-east-1 | Região AWS |
| `AWS_ACCOUNT_ID` | (accountAWS) | ID da conta AWS |
| `BUCKET_NAME` | storage-video-frame-gustavo | Bucket S3 |
| `LAMBDA_FUNCTION_NAME` | video-frame-extractor | Nome da função Lambda |

## Uso

### 1. Criar infraestrutura (bucket S3 + FFmpeg layer)

```bash
./scripts/01-create-infra.sh
```

### 2. Build e deploy da Lambda

```bash
./scripts/02-build-and-deploy.sh
```

### 3. Gerar vídeo de teste

```bash
# Vídeo de 10 segundos (padrão)
./scripts/03-generate-test-video.sh

# Vídeo de 30 segundos com nome customizado
./scripts/03-generate-test-video.sh 30 meu-video
```

### 4. Upload e monitoramento

```bash
./scripts/04-upload-and-monitor.sh test-video.mp4
```

O script faz upload do vídeo, aguarda o processamento e baixa o ZIP resultante.

### 5. Cleanup (remover todos os recursos)

```bash
./scripts/05-cleanup.sh
```

## Fluxo de Processamento

1. Upload do vídeo para `s3://storage-video-frame-gustavo/input/`
2. S3 Event dispara a Lambda
3. Lambda baixa o vídeo para `/tmp/`
4. FFmpeg extrai frames a 1 fps (1 frame por segundo de vídeo)
5. Frames são compactados em ZIP
6. ZIP é enviado para `s3://storage-video-frame-gustavo/output/`

## Operações Isoladas por Fase

Cada fase da solução pode ser manipulada de forma independente usando a AWS CLI.

### Fase 1 — Bucket S3

```bash
# Criar o bucket (us-east-1 não precisa de LocationConstraint)
aws s3api create-bucket --bucket storage-video-frame-gustavo --region us-east-1

# Criar os prefixes
aws s3api put-object --bucket storage-video-frame-gustavo --key "input/" --content-length 0
aws s3api put-object --bucket storage-video-frame-gustavo --key "output/" --content-length 0

# Listar conteúdo do bucket
aws s3 ls s3://storage-video-frame-gustavo/ --recursive

# Esvaziar o bucket
aws s3 rm s3://storage-video-frame-gustavo --recursive

# Deletar o bucket
aws s3api delete-bucket --bucket storage-video-frame-gustavo --region us-east-1
```

### Fase 2 — FFmpeg Lambda Layer

```bash
# Construir o ZIP do layer localmente
bash ffmpeg-layer/build-layer.sh

# Upload do layer para S3 (necessário por causa do tamanho ~28MB)
aws s3 cp ffmpeg-layer/ffmpeg-layer.zip s3://storage-video-frame-gustavo/layers/ffmpeg-layer.zip

# Publicar o layer a partir do S3
aws lambda publish-layer-version \
    --layer-name ffmpeg-layer \
    --description "FFmpeg static binary for video processing" \
    --content S3Bucket=storage-video-frame-gustavo,S3Key=layers/ffmpeg-layer.zip \
    --compatible-runtimes java17 \
    --region us-east-1

# Listar versões do layer
aws lambda list-layer-versions --layer-name ffmpeg-layer --region us-east-1

# Deletar uma versão específica do layer
aws lambda delete-layer-version --layer-name ffmpeg-layer --version-number 1 --region us-east-1
```

### Fase 3 — Build do Projeto Java

```bash
# Build completo (gera o fat JAR com shade plugin)
cd video-frame-extractor && mvn clean package

# Build sem testes
cd video-frame-extractor && mvn clean package -DskipTests

# Verificar o JAR gerado
ls -lh video-frame-extractor/target/video-frame-extractor-1.0.0.jar

# Upload do JAR para S3 (staging para deploy)
aws s3 cp video-frame-extractor/target/video-frame-extractor-1.0.0.jar \
    s3://storage-video-frame-gustavo/deploy/video-frame-extractor.jar
```

### Fase 4 — Lambda Function

```bash
# Criar a função (a partir do JAR no S3)
aws lambda create-function \
    --function-name video-frame-extractor \
    --runtime java17 \
    --role "arn:aws:iam::TROCARAACCOUNT:role/LabRole" \
    --handler "com.gustavo.videoframe.infrastructure.handler.LambdaHandler::handleRequest" \
    --code S3Bucket=storage-video-frame-gustavo,S3Key=deploy/video-frame-extractor.jar \
    --timeout 300 \
    --memory-size 1024 \
    --ephemeral-storage '{"Size": 512}' \
    --layers "arn:aws:lambda:us-east-1:TROCARAACCOUNT:layer:ffmpeg-layer:1" \
    --environment 'Variables={JAVA_TOOL_OPTIONS=-XX:+TieredCompilation -XX:TieredStopAtLevel=1}' \
    --region us-east-1

# Atualizar apenas o código (após novo build)
aws lambda update-function-code \
    --function-name video-frame-extractor \
    --s3-bucket storage-video-frame-gustavo \
    --s3-key deploy/video-frame-extractor.jar \
    --region us-east-1

# Atualizar apenas a configuração (ex: memória, timeout, layer)
aws lambda update-function-configuration \
    --function-name video-frame-extractor \
    --memory-size 2048 \
    --timeout 300 \
    --region us-east-1

# Verificar configuração atual
aws lambda get-function --function-name video-frame-extractor --region us-east-1

# Invocar manualmente (para testes)
aws lambda invoke \
    --function-name video-frame-extractor \
    --region us-east-1 \
    --cli-binary-format raw-in-base64-out \
    --payload '{
      "Records": [{
        "eventVersion":"2.1","eventSource":"aws:s3","awsRegion":"us-east-1",
        "eventTime":"2026-01-01T00:00:00.000Z","eventName":"ObjectCreated:Put",
        "userIdentity":{"principalId":"EXAMPLE"},
        "requestParameters":{"sourceIPAddress":"127.0.0.1"},
        "responseElements":{"x-amz-request-id":"EXAMPLE","x-amz-id-2":"EXAMPLE"},
        "s3":{
          "s3SchemaVersion":"1.0","configurationId":"test",
          "bucket":{"name":"storage-video-frame-gustavo","ownerIdentity":{"principalId":"EXAMPLE"},"arn":"arn:aws:s3:::storage-video-frame-gustavo"},
          "object":{"key":"input/test-video.mp4","size":118580,"eTag":"abc123","sequencer":"001"}
        }
      }]
    }' \
    /tmp/lambda-response.json && cat /tmp/lambda-response.json

# Deletar a função
aws lambda delete-function --function-name video-frame-extractor --region us-east-1
```

### Fase 5 — S3 Trigger (Event Notification)

```bash
# Adicionar permissão para S3 invocar a Lambda
aws lambda add-permission \
    --function-name video-frame-extractor \
    --statement-id s3-invoke-permission \
    --action lambda:InvokeFunction \
    --principal s3.amazonaws.com \
    --source-arn arn:aws:s3:::storage-video-frame-gustavo \
    --source-account TROCARAACCOUNT \
    --region us-east-1

# Configurar notificação do S3 (trigger automático)
aws s3api put-bucket-notification-configuration \
    --bucket storage-video-frame-gustavo \
    --notification-configuration '{
      "LambdaFunctionConfigurations": [{
        "Id": "VideoUploadTrigger",
        "LambdaFunctionArn": "arn:aws:lambda:us-east-1:TROCARAACCOUNT:function:video-frame-extractor",
        "Events": ["s3:ObjectCreated:Put", "s3:ObjectCreated:CompleteMultipartUpload"],
        "Filter": {"Key": {"FilterRules": [{"Name": "prefix", "Value": "input/"}]}}
      }]
    }'

# Verificar configuração de notificação atual
aws s3api get-bucket-notification-configuration --bucket storage-video-frame-gustavo

# Remover notificação (desabilitar trigger)
aws s3api put-bucket-notification-configuration \
    --bucket storage-video-frame-gustavo \
    --notification-configuration '{}'

# Remover permissão de invocação
aws lambda remove-permission \
    --function-name video-frame-extractor \
    --statement-id s3-invoke-permission \
    --region us-east-1
```

### Fase 6 — Upload e Download de Vídeos

```bash
# Upload de um vídeo para processamento
aws s3 cp meu-video.mp4 s3://storage-video-frame-gustavo/input/meu-video.mp4

# Verificar se o output foi gerado (polling manual)
aws s3api head-object --bucket storage-video-frame-gustavo --key output/meu-video.zip

# Download do ZIP com frames
aws s3 cp s3://storage-video-frame-gustavo/output/meu-video.zip ./meu-video.zip

# Listar conteúdo do ZIP
unzip -l meu-video.zip

# Extrair frames do ZIP
unzip meu-video.zip -d frames/
```

### Fase 7 — Monitoramento (CloudWatch Logs)

```bash
# Listar log streams da Lambda
aws logs describe-log-streams \
    --log-group-name /aws/lambda/video-frame-extractor \
    --order-by LastEventTime --descending --limit 3 \
    --region us-east-1

# Ver logs do stream mais recente
STREAM=$(aws logs describe-log-streams \
    --log-group-name /aws/lambda/video-frame-extractor \
    --order-by LastEventTime --descending --limit 1 \
    --query 'logStreams[0].logStreamName' --output text \
    --region us-east-1)

aws logs get-log-events \
    --log-group-name /aws/lambda/video-frame-extractor \
    --log-stream-name "$STREAM" \
    --limit 50 --region us-east-1 \
    --query 'events[*].message' --output text

# Ver logs em tempo real (últimos 5 minutos)
aws logs tail /aws/lambda/video-frame-extractor --since 5m --follow --region us-east-1
```

## Lambda Configuration

| Parâmetro | Valor |
|-----------|-------|
| Runtime | Java 17 |
| Memory | 1024 MB |
| Timeout | 300s (5 min) |
| Ephemeral Storage | 512 MB |
| Layer | FFmpeg estático (amd64) |

## Verificação

Após o processamento, o ZIP contém frames nomeados sequencialmente:
- `frame_0001.jpg` -> segundo 1 do vídeo
- `frame_0002.jpg` -> segundo 2 do vídeo
- ...

Para verificar:

```bash
unzip -l test-videos/output/test-video.zip
```
