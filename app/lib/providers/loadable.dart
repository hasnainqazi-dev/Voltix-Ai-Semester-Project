/// The state of one piece of data loaded from the API.
class Loadable<T> {
  const Loadable._({this.data, this.loading = false, this.error, this.loaded = false});

  /// Not requested yet.
  const Loadable.idle() : this._();

  /// Loading; keeps the previous data (if any) so the screen does not flash empty.
  Loadable<T> toLoading() => Loadable._(data: data, loading: true, loaded: loaded);

  factory Loadable.success(T data) => Loadable._(data: data, loaded: true);

  /// Failed; keeps the previous data so the screen can still show it with the error.
  Loadable<T> toFailure(String error) => Loadable._(data: data, error: error, loaded: true);

  final T? data;
  final bool loading;
  final String? error;
  final bool loaded; // a request has finished (with data or an error)

  bool get isIdle => !loading && !loaded;
  bool get hasData => data != null;
}
