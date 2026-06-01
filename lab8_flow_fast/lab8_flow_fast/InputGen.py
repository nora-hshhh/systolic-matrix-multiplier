import os
import numpy as np

# params
np.random.seed(1023)
sparsity = 0.35
B_BASE_ADDR = 32768
WORD_BYTES = 8


def get_matrix_size():
    size = int(os.environ.get("MATRIX_SIZE", "512"))
    if size <= 0 or size > 512 or size % WORD_BYTES != 0 or size % 2 != 0:
        raise ValueError("MATRIX_SIZE must be an even multiple of 8 in the range 8..512")
    return size

# convert a signed INT8 number to hexidemical string
def number_to_hex(number):
    number = int(number)
    if number < 0:
        # convert to two's complement
        number = 256 + number
    return hex(number)[2:].zfill(2)

# Main Entry
def main():
    matrix_size = get_matrix_size()
    words_per_row = matrix_size // WORD_BYTES

    # create two signed INT8 matrices packed into one array: A rows followed by B rows
    shape = (matrix_size * 2, matrix_size)
    array = np.random.randint(0, 256, size=shape).astype(np.int8)
    # set values to 0 with 10% probability
    array[np.random.rand(*shape) < sparsity] = 0
    print(array)

    with open("input_mem.csv", "w") as f:
        address = 0

        for i in range(matrix_size):
            for j in range(words_per_row):
                for k in range(WORD_BYTES):
                    f.write(f"{number_to_hex(array[i][WORD_BYTES * j + k])}")
                f.write("\n")
                address += 1

        while address < B_BASE_ADDR:
            f.write("0000000000000000\n")
            address += 1

        for i in range(matrix_size, matrix_size * 2):
            for j in range(words_per_row):
                for k in range(WORD_BYTES):
                    f.write(f"{number_to_hex(array[i][WORD_BYTES * j + k])}")
                f.write("\n")
                address += 1

    np.save('in.npy',array) 
    
if __name__=="__main__": 
    main()
