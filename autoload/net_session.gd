extends Node
## NetSession — хост/клиент (ENet), роли (бриф 11.2, этап M7).
## Заглушка: в M0 сеть НЕ делаем. Архитектура к ней уже готова: всё состояние
## меняется только через методы GameState, сигналы идут через EventBus.

# TODO(M7): лобби 1-4 игрока, ENet-хост/клиент.
# TODO(M7): MultiplayerSpawner / MultiplayerSynchronizer для актёров.
# TODO(M7): экономика, арена и Heat — RPC на хост (сервер-авторитет, бриф 11.1).
# TODO(M7): drop-in/drop-out в любую фазу.
