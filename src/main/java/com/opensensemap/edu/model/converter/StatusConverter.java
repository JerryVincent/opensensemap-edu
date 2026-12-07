package com.opensensemap.edu.model.converter;

import com.opensensemap.edu.model.entity.Device;
import jakarta.persistence.AttributeConverter;
import jakarta.persistence.Converter;

@Converter(autoApply = true)
public class StatusConverter implements AttributeConverter<Device.Status, String> {

    @Override
    public String convertToDatabaseColumn(Device.Status status) {
        return status == null ? null : status.name().toLowerCase();
    }

    @Override
    public Device.Status convertToEntityAttribute(String value) {
        if (value == null) return null;
        try {
            return Device.Status.valueOf(value.toUpperCase());
        } catch (IllegalArgumentException e) {
            return Device.Status.INACTIVE;
        }
    }
}
