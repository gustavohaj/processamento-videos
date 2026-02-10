package com.gustavo.videoframe.application.gateway;

import com.gustavo.videoframe.domain.entity.Frame;

import java.nio.file.Path;
import java.util.List;

public interface FrameExtractorGateway {

    List<Frame> extract(Path videoPath, Path outputDir);
}
