import '../../../core/constants/roles.dart';
import '../../auth/domain/app_user.dart';

/// Ruta base de las remisiones: dentro del panel para el admin, y suelta para
/// quien tiene el módulo.
String remissionsBase(AppUser? user) =>
    (user?.isAdmin ?? false) ? '/admin/remissions' : '/remissions';

/// ¿Puede generar remisiones? El admin siempre; el resto, con nivel "operar".
bool canOperateRemissions(AppUser? user) =>
    user != null &&
    (user.isAdmin || user.can(AppModule.remissions, Access.operate));
