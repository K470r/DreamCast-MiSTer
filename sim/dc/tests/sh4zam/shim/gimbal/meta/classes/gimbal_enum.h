#pragma once
// el único GBL_ENUM de las pruebas de sh4zam: el resultado de sus comparaciones de velocidad (que aquí no se usan)
#define GBL_ENUM(name, ...) typedef enum name { SHZ_BENCHMARK_EQUAL, SHZ_BENCHMARK_GAINZ, SHZ_BENCHMARK_APPROX, SHZ_BENCHMARK_SKETCH, SHZ_BENCHMARK_LOSSEZ } name;
