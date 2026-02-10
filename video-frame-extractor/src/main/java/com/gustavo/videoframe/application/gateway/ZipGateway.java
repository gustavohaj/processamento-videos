package com.gustavo.videoframe.application.gateway;

import com.gustavo.videoframe.domain.entity.Frame;

import java.nio.file.Path;
import java.util.List;

public interface ZipGateway {

    Path createZip(List<Frame> frames, Path outputPath);
}
