package com.opensensemap.edu;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.scheduling.annotation.EnableScheduling;

@SpringBootApplication
@EnableScheduling
public class OpenSenseMapEducationalToolApplication {

	public static void main(String[] args) {
		SpringApplication.run(OpenSenseMapEducationalToolApplication.class, args);
	}

}
