package com.gustavo.videoframe.infrastructure.gateway;

import com.gustavo.videoframe.application.gateway.ZipGateway;
import com.gustavo.videoframe.domain.entity.Frame;
import com.gustavo.videoframe.domain.exception.VideoProcessingException;
import org.apache.logging.log4j.LogManager;
import org.apache.logging.log4j.Logger;

import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.zip.ZipEntry;
import java.util.zip.ZipOutputStream;

public class JavaZipGateway implements ZipGateway {

    private static final Logger logger = LogManager.getLogger(JavaZipGateway.class);

    @Override
    public Path createZip(List<Frame> frames, Path outputPath) {
        try (ZipOutputStream zos = new ZipOutputStream(new FileOutputStream(outputPath.toFile()))) {
            for (Frame frame : frames) {
                ZipEntry entry = new ZipEntry(frame.name());
                zos.putNextEntry(entry);
                Files.copy(frame.path(), zos);
                zos.closeEntry();
                logger.debug("Added frame to ZIP: {}", frame.name());
            }
            logger.info("Created ZIP with {} frames at {}", frames.size(), outputPath);
            return outputPath;
        } catch (IOException e) {
            throw new VideoProcessingException("Failed to create ZIP file", e);
        }
    }
}
