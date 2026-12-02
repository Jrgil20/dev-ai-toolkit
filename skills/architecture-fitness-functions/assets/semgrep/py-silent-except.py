def risky_call() -> int:
    return 1


def bad_bare_except() -> None:
    # ruleid: py-silent-except
    try:
        risky_call()
    except:
        pass


def bad_exception_pass() -> None:
    # ruleid: py-silent-except
    try:
        risky_call()
    except Exception as exc:
        pass


def good_handled_except() -> int:
    # ok: py-silent-except
    try:
        return risky_call()
    except ValueError as exc:
        raise RuntimeError("fallo de validación") from exc
