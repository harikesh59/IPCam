Duration reconnectDelay(int failures) => Duration(
  seconds: switch (failures) {
    <= 1 => 2,
    2 => 4,
    3 => 8,
    4 => 16,
    _ => 30,
  },
);
