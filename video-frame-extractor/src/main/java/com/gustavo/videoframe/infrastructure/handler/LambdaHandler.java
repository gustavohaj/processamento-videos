package com.gustavo.videoframe.infrastructure.handler;

import com.amazonaws.services.lambda.runtime.Context;
import com.amazonaws.services.lambda.runtime.RequestHandler;
import com.amazonaws.services.lambda.runtime.events.S3Event;
import com.amazonaws.services.lambda.runtime.events.models.s3.S3EventNotification;
import com.gustavo.videoframe.application.usecase.ProcessVideoUseCase;
import com.gustavo.videoframe.domain.entity.FrameExtractionResult;
import com.gustavo.videoframe.domain.entity.Video;
import com.gustavo.videoframe.infrastructure.config.AppConfig;
import org.apache.logging.log4j.LogManager;
import org.apache.logging.log4j.Logger;

import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.nio.file.DirectoryStream;
import java.nio.file.Files;
import java.nio.file.Path;

public class LambdaHandler implements RequestHandler<S3Event, String> {

    private static final Logger logger = LogManager.getLogger(LambdaHandler.class);

    private final ProcessVideoUseCase processVideoUseCase;

    public LambdaHandler() {
        AppConfig config = new AppConfig();
        this.processVideoUseCase = config.processVideoUseCase();
    }

    @Override
    public String handleRequest(S3Event s3Event, Context context) {
        logger.info("Received S3 event with {} records", s3Event.getRecords().size());

        for (S3EventNotification.S3EventNotificationRecord record : s3Event.getRecords()) {
            String bucket = record.getS3().getBucket().getName();
            String key = URLDecoder.decode(record.getS3().getObject().getKey(), StandardCharsets.UTF_8);

            logger.info("Processing: bucket={}, key={}", bucket, key);

            // Extract filename from the key (remove prefix)
            String fileName = key.contains("/") ? key.substring(key.lastIndexOf('/') + 1) : key;

            if (fileName.isBlank()) {
                logger.warn("Skipping empty filename for key: {}", key);
                continue;
            }

            try {
                // Clean /tmp before processing
                cleanTmpDir();

                Video video = new Video(bucket, key, fileName);
                FrameExtractionResult result = processVideoUseCase.execute(video);

                logger.info("Successfully processed video: {} - Extracted {} frames",
                        fileName, result.frameCount());

            } catch (Exception e) {
                logger.error("Error processing video {}: {}", key, e.getMessage(), e);
                throw e;
            }
        }

        return "OK";
    }

    private void cleanTmpDir() {
        try {
            Path tmpDir = Path.of("/tmp");
            try (DirectoryStream<Path> stream = Files.newDirectoryStream(tmpDir)) {
                for (Path entry : stream) {
                    if (Files.isDirectory(entry)) {
                        deleteRecursively(entry);
                    } else {
                        Files.deleteIfExists(entry);
                    }
                }
            }
            logger.info("Cleaned /tmp directory");
        } catch (Exception e) {
            logger.warn("Failed to clean /tmp directory: {}", e.getMessage());
        }
    }

    private void deleteRecursively(Path dir) throws Exception {
        try (DirectoryStream<Path> stream = Files.newDirectoryStream(dir)) {
            for (Path entry : stream) {
                if (Files.isDirectory(entry)) {
                    deleteRecursively(entry);
                } else {
                    Files.deleteIfExists(entry);
                }
            }
        }
        Files.deleteIfExists(dir);
    }
}
