import os
import numpy as np


MATRIX_SIZE = int(os.environ.get("MATRIX_SIZE", "512"))
B_BASE_ADDR = 32768
WORD_BYTES = 8
if MATRIX_SIZE <= 0 or MATRIX_SIZE > 512 or MATRIX_SIZE % WORD_BYTES != 0 or MATRIX_SIZE % 2 != 0:
    raise ValueError("MATRIX_SIZE must be an even multiple of 8 in the range 8..512")
INPUT_WORDS_PER_ROW = MATRIX_SIZE // 8
RESULT_WORDS_PER_ROW = MATRIX_SIZE // 2


def hex_to_signed(value, bits):
    number = int(value, 16)
    sign_bit = 1 << (bits - 1)
    if number & sign_bit:
        number -= 1 << bits
    return number


def read_input_mem(file_name="input_mem.csv"):
    array = np.zeros((MATRIX_SIZE * 2, MATRIX_SIZE), dtype=np.int8)

    with open(file_name, "r") as f:
        lines = [line.strip() for line in f]

        for row in range(MATRIX_SIZE):
            for word_index in range(INPUT_WORDS_PER_ROW):
                line_number = row * INPUT_WORDS_PER_ROW + word_index + 1
                line = lines[line_number - 1]
                if len(line) != 16:
                    raise ValueError(
                        f"{file_name}:{line_number} "
                        f"expected 16 hex chars, got {len(line)}"
                    )

                for lane in range(8):
                    byte_hex = line[lane * 2 : lane * 2 + 2]
                    array[row, word_index * 8 + lane] = hex_to_signed(byte_hex, 8)

        for row in range(MATRIX_SIZE):
            for word_index in range(INPUT_WORDS_PER_ROW):
                line_number = B_BASE_ADDR + row * INPUT_WORDS_PER_ROW + word_index + 1
                line = lines[line_number - 1]
                if len(line) != 16:
                    raise ValueError(
                        f"{file_name}:{line_number} "
                        f"expected 16 hex chars, got {len(line)}"
                    )

                for lane in range(8):
                    byte_hex = line[lane * 2 : lane * 2 + 2]
                    array[MATRIX_SIZE + row, word_index * 8 + lane] = hex_to_signed(byte_hex, 8)

    return array


def read_result_mem(file_name="result_mem.csv"):
    array = np.zeros((MATRIX_SIZE, MATRIX_SIZE), dtype=np.int32)

    with open(file_name, "r") as f:
        for row in range(MATRIX_SIZE):
            for word_index in range(RESULT_WORDS_PER_ROW):
                line_number = row * RESULT_WORDS_PER_ROW + word_index + 1
                line = f.readline().strip()
                if len(line) != 16:
                    raise ValueError(
                        f"{file_name}:{line_number} expected 16 hex chars, got {len(line)}"
                    )
                if "x" in line.lower() or "z" in line.lower():
                    raise ValueError(f"{file_name}:{line_number} contains unknown bits: {line}")

                even_col = word_index * 2
                array[row, even_col] = hex_to_signed(line[0:8], 32)
                array[row, even_col + 1] = hex_to_signed(line[8:16], 32)

    return array


def find_result_file():
    candidates = [
        os.path.join("obj_dir", "result_mem.csv"),
        "result_mem.csv",
    ]

    for candidate in candidates:
        if os.path.exists(candidate):
            with open(candidate, "r") as f:
                first_line = f.readline().strip()
            if len(first_line) == 16 and "x" not in first_line.lower() and "z" not in first_line.lower():
                return candidate

    raise FileNotFoundError(
        "No valid result_mem.csv found. Run Verilator again and make sure the result "
        "file has 16 hex chars per line with no x/z bits."
    )


def main():
    input_array = read_input_mem("input_mem.csv")
    saved_input = np.load("in.npy")

    if not np.array_equal(input_array, saved_input):
        raise ValueError("input_mem.csv does not match in.npy")

    print("Input check: Correct!")

    a_matrix = input_array[0:MATRIX_SIZE, :].astype(np.int32)
    b_matrix = input_array[MATRIX_SIZE : MATRIX_SIZE * 2, :].astype(np.int32)
    correct_result = a_matrix @ b_matrix

    result_file = find_result_file()
    result_array = read_result_mem(result_file)

    diff = correct_result.astype(np.float64) - result_array.astype(np.float64)
    loss = np.sum(diff * diff)
    denom = np.sum(correct_result.astype(np.float64) ** 2)
    relative_loss = loss / denom if denom != 0 else 0.0

    print(f"Result file: {result_file}")
    print(f">>loss is {loss}")
    print(f">>relative_loss is {relative_loss}")

    if loss == 0:
        print("PASS")
    else:
        max_abs_error = np.max(np.abs(correct_result - result_array))
        print(f"FAIL: max_abs_error is {max_abs_error}")


if __name__ == "__main__":
    main()
