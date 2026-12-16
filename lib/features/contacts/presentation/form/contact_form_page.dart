import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/contact.dart';
import '../../domain/validation/contact_validators.dart';
import '../widgets/status_view.dart';
import 'contact_form_cubit.dart';

class ContactFormPage extends StatelessWidget {
  const ContactFormPage({super.key});

  @override
  Widget build(BuildContext context) {
    final isNew = context.read<ContactFormCubit>().contactId == null;
    return Scaffold(
      appBar: AppBar(title: Text(isNew ? 'New contact' : 'Edit contact')),
      body: BlocConsumer<ContactFormCubit, ContactFormState>(
        listener: (context, state) {
          final messenger = ScaffoldMessenger.of(context);
          if (state.status == FormStatus.saved) {
            messenger.showSnackBar(
              const SnackBar(content: Text('Contact saved')),
            );
            context.pop();
          } else if (state.error != null) {
            messenger.showSnackBar(SnackBar(content: Text(state.error!)));
          }
        },
        builder: (context, state) => switch (state.status) {
          FormStatus.loading => const Center(
            child: CircularProgressIndicator(),
          ),
          FormStatus.notFound => const SingleChildScrollView(
            child: StatusView(
              icon: Icons.person_off_outlined,
              title: 'Contact not found',
              message: 'It may have been deleted.',
            ),
          ),
          _ => _Fields(
            initial: state.initial,
            isBusy: state.status != FormStatus.editing,
          ),
        },
      ),
    );
  }
}

class _Fields extends StatefulWidget {
  const _Fields({required this.initial, required this.isBusy});

  final ContactDetails initial;
  final bool isBusy;

  @override
  State<_Fields> createState() => _FieldsState();
}

class _FieldsState extends State<_Fields> {
  final _formKey = GlobalKey<FormState>();
  var _autovalidate = AutovalidateMode.disabled;

  late final _firstName = _controller(widget.initial.firstName);
  late final _lastName = _controller(widget.initial.lastName);
  late final _email = _controller(widget.initial.email);
  late final _phone = _controller(widget.initial.phone);
  late final _company = _controller(widget.initial.company);
  late final _jobTitle = _controller(widget.initial.jobTitle);
  late final _address = _controller(widget.initial.address);
  late final _city = _controller(widget.initial.city);
  final _controllers = <TextEditingController>[];

  TextEditingController _controller(String text) {
    final controller = TextEditingController(text: text);
    _controllers.add(controller);
    return controller;
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) {
      // From now on, clear each message as soon as it is fixed.
      setState(() => _autovalidate = AutovalidateMode.onUserInteraction);
      return;
    }
    context.read<ContactFormCubit>().save(
      ContactDetails(
        firstName: _firstName.text,
        lastName: _lastName.text,
        email: _email.text,
        phone: _phone.text,
        company: _company.text,
        jobTitle: _jobTitle.text,
        address: _address.text,
        city: _city.text,
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    FormFieldValidator<String>? validator,
    TextInputType? keyboardType,
    TextCapitalization capitalization = TextCapitalization.words,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: keyboardType,
      textCapitalization: capitalization,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(labelText: label, errorMaxLines: 3),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // A Column, not a lazy list, so off-screen fields are still validated.
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Form(
              key: _formKey,
              autovalidateMode: _autovalidate,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _field(
                    'First name *',
                    _firstName,
                    validator: ContactValidators.firstName,
                  ),
                  _field(
                    'Last name',
                    _lastName,
                    validator: ContactValidators.lastName,
                  ),
                  _field(
                    'Email *',
                    _email,
                    validator: ContactValidators.email,
                    keyboardType: TextInputType.emailAddress,
                    capitalization: TextCapitalization.none,
                  ),
                  _field(
                    'Phone *',
                    _phone,
                    validator: ContactValidators.phone,
                    keyboardType: TextInputType.phone,
                  ),
                  _field('Company', _company),
                  _field('Job title', _jobTitle),
                  _field('Address', _address),
                  _field('City', _city),
                  FilledButton(
                    onPressed: widget.isBusy ? null : _submit,
                    child: const Text('Save'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
