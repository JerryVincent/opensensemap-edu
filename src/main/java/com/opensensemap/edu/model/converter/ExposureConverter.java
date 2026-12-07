package com.opensensemap.edu.model.converter;

import com.opensensemap.edu.model.entity.Device;
import jakarta.persistence.AttributeConverter;
import jakarta.persistence.Converter;

@Converter(autoApply = true)
public class ExposureConverter implements AttributeConverter<Device.Exposure, String> {

    @Override
    public String convertToDatabaseColumn(Device.Exposure exposure) {
        return exposure == null ? null : exposure.name().toLowerCase();
    }

    @Override
    public Device.Exposure convertToEntityAttribute(String value) {
        if (value == null) return null;
        try {
            return Device.Exposure.valueOf(value.toUpperCase());
        } catch (IllegalArgumentException e) {
            return Device.Exposure.UNKNOWN;
        }
    }
}
