package com.gustavo.videoframe.infrastructure.gateway;

import com.gustavo.videoframe.application.gateway.FrameExtractorGateway;
import com.gustavo.videoframe.domain.entity.Frame;
import com.gustavo.videoframe.domain.exception.FrameExtractionException;
import org.apache.logging.log4j.LogManager;
import org.apache.logging.log4j.Logger;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.nio.file.DirectoryStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.concurrent.TimeUnit;

public class FFmpegFrameExtractorGateway implements FrameExtractorGateway {

    private static final Logger logger = LogManager.getLogger(FFmpegFrameExtractorGateway.class);
    private static final String FFMPEG_PATH = "/opt/bin/ffmpeg";
    private static final int TIMEOUT_SECONDS = 240;

    @Override
    public List<Frame> extract(Path videoPath, Path outputDir) {
        try {
            Files.createDirectories(outputDir);

            String outputPattern = outputDir.resolve("frame_%04d.jpg").toString();

            List<String> command = List.of(
                    FFMPEG_PATH,
                    "-i", videoPath.toString(),
                    "-vf", "fps=1",
                    "-q:v", "2",
                    outputPattern
            );

            logger.info("Executing FFmpeg command: {}", String.join(" ", command));

            ProcessBuilder processBuilder = new ProcessBuilder(command);
            processBuilder.redirectErrorStream(true);
            Process process = processBuilder.start();

            StringBuilder output = new StringBuilder();
            try (BufferedReader reader = new BufferedReader(new InputStreamReader(process.getInputStream()))) {
                String line;
                while ((line = reader.readLine()) != null) {
                    output.append(line).append("\n");
                    logger.debug("FFmpeg: {}", line);
                }
            }

            boolean finished = process.waitFor(TIMEOUT_SECONDS, TimeUnit.SECONDS);
            if (!finished) {
                process.destroyForcibly();
                throw new FrameExtractionException("FFmpeg timed out after " + TIMEOUT_SECONDS + " seconds");
            }

            int exitCode = process.exitValue();
            if (exitCode != 0) {
                logger.error("FFmpeg output: {}", output);
                throw new FrameExtractionException("FFmpeg exited with code " + exitCode + ": " + output);
            }

            // Collect extracted frames
            List<Frame> frames = new ArrayList<>();
            try (DirectoryStream<Path> stream = Files.newDirectoryStream(outputDir, "frame_*.jpg")) {
                for (Path framePath : stream) {
                    frames.add(new Frame(framePath.getFileName().toString(), framePath));
                }
            }

            frames.sort(Comparator.comparing(Frame::name));
            logger.info("Extracted {} frames from {}", frames.size(), videoPath.getFileName());

            if (frames.isEmpty()) {
                throw new FrameExtractionException("No frames extracted from video: " + videoPath);
            }

            return frames;

        } catch (FrameExtractionException e) {
            throw e;
        } catch (Exception e) {
            throw new FrameExtractionException("Failed to extract frames from video", e);
        }
    }
}
