/// 写用例的唯一入口。查询可以直接使用只读接口与 Stream。
abstract interface class CommandHandler<C, R> {
  Future<R> handle(C command);
}

/// 实现负责在回调成功时提交、抛出异常时回滚。
abstract interface class UnitOfWork {
  Future<T> run<T>(Future<T> Function() action);
}

/// 只包装本地写入。网络请求和耗时计算应在事务开始前完成。
final class TransactionalHandler<C, R> implements CommandHandler<C, R> {
  const TransactionalHandler(this._unit, this._handler);

  final UnitOfWork _unit;
  final CommandHandler<C, R> _handler;

  @override
  Future<R> handle(C command) => _unit.run(() => _handler.handle(command));
}
