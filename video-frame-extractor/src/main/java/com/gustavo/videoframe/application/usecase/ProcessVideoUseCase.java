package com.gustavo.videoframe.application.usecase;

import com.gustavo.videoframe.application.gateway.FrameExtractorGateway;
import com.gustavo.videoframe.application.gateway.StorageGateway;
import com.gustavo.videoframe.application.gateway.ZipGateway;
import com.gustavo.videoframe.domain.entity.Frame;
import com.gustavo.videoframe.domain.entity.FrameExtractionResult;
import com.gustavo.videoframe.domain.entity.Video;
import com.gustavo.videoframe.domain.exception.VideoProcessingException;
import org.apache.logging.log4j.LogManager;
import org.apache.logging.log4j.Logger;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;

public class ProcessVideoUseCase {

    private static final Logger logger = LogManager.getLogger(ProcessVideoUseCase.class);
    private static final Path TMP_DIR = Path.of("/tmp");

    private final StorageGateway storageGateway;
    private final FrameExtractorGateway frameExtractorGateway;
    private final ZipGateway zipGateway;

    public ProcessVideoUseCase(StorageGateway storageGateway,
                               FrameExtractorGateway frameExtractorGateway,
                               ZipGateway zipGateway) {
        this.storageGateway = storageGateway;
        this.frameExtractorGateway = frameExtractorGateway;
        this.zipGateway = zipGateway;
    }

    public FrameExtractionResult execute(Video video) {
        logger.info("Starting processing for video: {}/{}", video.bucket(), video.key());

        try {
            // 1. Download video from S3
            Path videoPath = TMP_DIR.resolve(video.fileName());
            logger.info("Downloading video to {}", videoPath);
            storageGateway.download(video.bucket(), video.key(), videoPath);
            logger.info("Video downloaded successfully, size: {} bytes", Files.size(videoPath));

            // 2. Extract frames at 1 fps
            Path framesDir = TMP_DIR.resolve("frames_" + video.baseName());
            Files.createDirectories(framesDir);
            logger.info("Extracting frames to {}", framesDir);
            List<Frame> frames = frameExtractorGateway.extract(videoPath, framesDir);
            logger.info("Extracted {} frames", frames.size());

            // 3. Create ZIP with frames
            Path zipPath = TMP_DIR.resolve(video.baseName() + ".zip");
            logger.info("Creating ZIP at {}", zipPath);
            zipGateway.createZip(frames, zipPath);
            logger.info("ZIP created successfully, size: {} bytes", Files.size(zipPath));

            // 4. Upload ZIP to S3
            String outputKey = "output/" + video.baseName() + ".zip";
            logger.info("Uploading ZIP to {}/{}", video.bucket(), outputKey);
            storageGateway.upload(video.bucket(), outputKey, zipPath);
            logger.info("ZIP uploaded successfully");

            return new FrameExtractionResult(frames, zipPath);

        } catch (Exception e) {
            logger.error("Error processing video: {}", e.getMessage(), e);
            throw new VideoProcessingException("Failed to process video: " + video.key(), e);
        }
    }
}
